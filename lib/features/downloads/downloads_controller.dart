import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/download/download_choice.dart';
import '../../core/download/download_engine.dart';
import '../../core/download/failure.dart';
import '../../core/download/file_names.dart';
import '../../core/download/sites.dart';
import '../../core/download/wish.dart';
import '../../core/tools/tools_runner.dart';
import '../history/history.dart';
import '../settings/settings.dart';
import '../updates/updates.dart';
import 'job.dart';

/// The app's own folder for unfinished downloads (set in main).
final workFolderProvider = Provider<Directory>((ref) => throw UnimplementedError('set in main'));

/// The helper programs (set in main, where newer ones are added).
final toolsProvider = Provider<ToolPaths>((ref) => ToolPaths.find());

final engineProvider = Provider<DownloadEngine>(
  (ref) => DownloadEngine(tools: ref.watch(toolsProvider), workFolder: ref.watch(workFolderProvider)),
);

final jobStoreProvider = Provider<JobStore>(
  (ref) => JobStore(File(p.join(ref.watch(workFolderProvider).path, 'downloads.json'))),
);

final saveFolderProvider = FutureProvider<Directory>((ref) async {
  final chosen = ref.watch(settingsProvider.select((s) => s.folder));
  if (chosen != null) return Directory(chosen);
  final downloads = await getDownloadsDirectory();
  final base = downloads?.path ?? p.join(Platform.environment['USERPROFILE'] ?? r'C:\', 'Downloads');
  return Directory(p.join(base, 'MICBOL Downloader'));
});

/// How long a site rests after "too many requests" or a robot check: first, second, third time.
final sitePausesProvider = Provider<List<Duration>>(
  (ref) => const [Duration(minutes: 3), Duration(minutes: 10), Duration(minutes: 30)],
);

/// What a new row needs.
class NewJob {
  const NewJob({
    required this.link,
    required this.title,
    required this.wish,
    this.thumbnail,
    this.saveIn,
    this.folder,
    this.number,
    this.reading,
  });

  final FoundLink link;
  final String title;
  final Wish wish;
  final String? thumbnail;

  /// The folder chosen for it; null = the one in Settings.
  final String? saveIn;
  final String? folder;
  final String? number;

  /// The link's answer when it was already read.
  final Reading? reading;
}

final downloadsProvider = NotifierProvider<DownloadsController, List<DownloadJob>>(DownloadsController.new);

class DownloadsController extends Notifier<List<DownloadJob>> {
  final Map<String, CancelToken> _tokens = {};
  final Map<String, Future<void>> _runs = {};
  final Map<String, Reading> _readings = {};
  final Map<SiteId, DateTime> _resting = {};
  Timer? _restTimer;
  CancelToken? _early;
  int _counter = 0;
  bool _closing = false;

  /// Kept: a download that is ending may still need it after the list itself is gone.
  late DownloadEngine _engine;

  /// Downloads at the same time.
  int get _most => ref.read(settingsProvider).atOnce;

  @override
  List<DownloadJob> build() {
    _engine = ref.read(engineProvider);
    ref.onDispose(() => _restTimer?.cancel());
    ref.listen(settingsProvider.select((s) => s.atOnce), (_, _) => _pump());
    final jobs = ref.watch(jobStoreProvider).load();
    unawaited(_engine.cleanOldWork({for (final j in jobs) j.id}));
    return jobs;
  }

  DownloadJob? _job(String id) => state.where((j) => j.id == id).firstOrNull;

  void _update(String id, DownloadJob Function(DownloadJob) change, {bool save = true}) {
    if (!ref.mounted) return;
    state = [for (final j in state) j.id == id ? change(j) : j];
    if (save) ref.read(jobStoreProvider).save(state);
  }

  void _set(String id, JobStatus status) => _update(id, (j) => j.copyWith(status: status));

  void add(List<NewJob> items) {
    final now = DateTime.now();
    final jobs = <DownloadJob>[];
    for (final item in items) {
      final id = 'dl-${now.microsecondsSinceEpoch}-${_counter++}';
      if (item.reading != null) _readings[id] = item.reading!;
      jobs.add(
        DownloadJob(
          id: id,
          link: item.link,
          title: item.title,
          wish: item.wish,
          added: now,
          thumbnail: item.thumbnail,
          saveIn: item.saveIn,
          folder: item.folder,
          number: item.number,
        ),
      );
    }
    state = [...state, ...jobs];
    ref.read(jobStoreProvider).save(state);
    _pump();
  }

  /// Starts what can start: as many at a time as Settings say, not from a site that is resting.
  void _pump() {
    if (_closing || !ref.mounted) return;
    final now = DateTime.now();
    _resting.removeWhere((_, until) => !until.isAfter(now));
    for (final job in state) {
      if (_runs.length >= _most) break;
      if (_runs.containsKey(job.id)) continue;
      final rests = _resting.containsKey(job.link.site.id);
      if (job.status == JobStatus.queued && rests) {
        _set(job.id, JobStatus.waitingSite);
      } else if ((job.status == JobStatus.queued || job.status == JobStatus.waitingSite) && !rests) {
        _start(job);
      }
    }
    _restTimer?.cancel();
    if (_resting.isNotEmpty) {
      final next = _resting.values.reduce((a, b) => a.isBefore(b) ? a : b);
      _restTimer = Timer(next.difference(now) + const Duration(milliseconds: 50), _pump);
    }
    _readNext();
  }

  /// While others download, the next link is read already, so it can start at once.
  void _readNext() {
    if (_early != null || _runs.length < _most) return;
    final next = state.where((j) => j.status == JobStatus.queued && !_runs.containsKey(j.id)).firstOrNull;
    if (next == null || _readings.containsKey(next.id)) return;
    final token = _early = CancelToken();
    unawaited(() async {
      try {
        final reading = await _engine.read(next.link, cancel: token);
        if (ref.mounted && _job(next.id)?.status == JobStatus.queued) {
          _readings[next.id] = reading;
          _update(next.id, (j) => j.copyWith(title: reading.info.title, thumbnail: reading.info.thumbnail));
        } else {
          await _engine.forget(reading);
        }
      } on Object {
        // It is read again when its turn comes, and problems are told then.
      } finally {
        _early = null;
      }
    }());
  }

  void _start(DownloadJob job) {
    final token = _tokens[job.id] = CancelToken();
    _update(job.id, (j) => j.copyWith(status: JobStatus.running, failure: () => null));
    _runs[job.id] = _run(job.id, token).whenComplete(() {
      _runs.remove(job.id);
      _tokens.remove(job.id);
      _pump();
    });
  }

  Future<void> _run(String id, CancelToken token) async {
    Reading? reading;
    var updated = false;
    try {
      while (true) {
        final job = _job(id)!;
        try {
          reading = _readings.remove(id);
          if (reading == null || !reading.fresh) reading = await _engine.read(job.link, cancel: token);
          await _save(job, reading, token);
          return;
        } on DownloadFailure catch (e) {
          if (e.kind == FailureKind.outdated && !updated) {
            // The site changed: a newer yt-dlp may know it. Tried again once.
            updated = true;
            if (!await ref.read(updatesProvider.notifier).helpsAfterFailure()) rethrow;
            if (token.cancelled) throw const DownloadFailure(FailureKind.cancelled);
            if (reading != null) await _engine.forget(reading);
            continue;
          }
          if (e.kind != FailureKind.network) rethrow;
          // While reading: wait for the internet, then read again. (While saving the engine waits by itself.)
          if (reading != null) rethrow;
          _set(id, JobStatus.waitingInternet);
          await _engine.waitForSite(job.link, cancel: token);
          _set(id, JobStatus.running);
          await Future.any([Future<void>.delayed(const Duration(seconds: 2)), token.whenCancelled]);
        }
      }
    } on DownloadFailure catch (e) {
      _stopped(id, e.kind, token);
    } on Object {
      _stopped(id, FailureKind.unknown, token);
    } finally {
      if (reading != null) await _engine.forget(reading);
    }
  }

  Future<void> _save(DownloadJob job, Reading reading, CancelToken token) async {
    final option = reading.info.isList ? null : optionFor(job.wish, reading.info);
    if (option == null) throw const DownloadFailure(FailureKind.unsupported);
    final startsAgain = job.formats != null && job.formats != option.formats;
    if (startsAgain) await _engine.discard(job.id);
    _update(
      job.id,
      (j) => j.copyWith(
        title: reading.info.title,
        thumbnail: reading.info.thumbnail,
        formats: option.formats,
        note: startsAgain ? 'The site changed the file, so it started again.' : null,
      ),
    );
    final base = job.saveIn == null ? await ref.read(saveFolderProvider.future) : Directory(job.saveIn!);
    final folder = job.folder == null ? base : Directory(p.join(base.path, cleanFileName(job.folder!)));
    final saved = await _engine.download(
      reading,
      option,
      folder,
      id: job.id,
      cancel: token,
      nameStart: job.number == null ? '' : '${job.number} ',
      nameEnd: job.wish.nameEnd,
      onProgress: (now) {
        if (!token.cancelled) _update(job.id, (j) => j.copyWith(progress: () => now), save: false);
      },
      onWaiting: (waiting) {
        if (!token.cancelled) _set(job.id, waiting ? JobStatus.waitingInternet : JobStatus.running);
      },
    );
    final noSubtitles =
        job.wish.subtitles != null &&
        !option.isAudio &&
        (option.choice.subtitles == Subtitles.off || saved.withoutSubtitles);
    _update(
      job.id,
      (j) => j.copyWith(
        status: JobStatus.done,
        file: saved.file,
        note: !noSubtitles
            ? null
            : saved.withoutSubtitles
            ? 'Saved without subtitles: the site refused them for now. Try again later from History.'
            : 'Saved, but the subtitles were not available.',
      ),
    );
    // Not waited for: the next download starts at once.
    if (ref.read(settingsProvider).keepHistory) unawaited(_remember(job, reading.info.title, saved.file));
  }

  Future<void> _remember(DownloadJob job, String title, File file) async {
    int? bytes;
    try {
      bytes = await file.length();
    } on FileSystemException {
      // moved away already
    }
    if (!ref.mounted) return;
    ref
        .read(historyProvider.notifier)
        .add(
          HistoryEntry(
            link: job.link,
            title: title,
            wish: job.wish,
            path: file.path,
            saved: DateTime.now(),
            bytes: bytes,
            folder: job.folder,
            number: job.number,
          ),
        );
  }

  void _stopped(String id, FailureKind kind, CancelToken token) {
    if (!ref.mounted) return;
    final job = _job(id);
    if (job == null) return;
    if (token.cancelled) {
      // "Continue" was pressed while it was still stopping: it starts again right after this.
      if (job.status != JobStatus.queued) _set(id, JobStatus.paused);
      return;
    }
    final pauses = ref.read(sitePausesProvider);
    if ((kind == FailureKind.botCheck || kind == FailureKind.tooManyRequests) && job.sitePauses < pauses.length) {
      // The whole site rests: more questions would only make it longer.
      final until = DateTime.now().add(pauses[job.sitePauses]);
      final now = _resting[job.link.site.id];
      if (now == null || now.isBefore(until)) _resting[job.link.site.id] = until;
      _update(id, (j) => j.copyWith(status: JobStatus.waitingSite, sitePauses: j.sitePauses + 1));
      return;
    }
    _update(id, (j) => j.copyWith(status: JobStatus.failed, failure: () => kind));
  }

  /// When the site of [job] is asked again (null: not resting).
  DateTime? restsUntil(DownloadJob job) => _resting[job.link.site.id];

  // ---- buttons ---------------------------------------------------------------------------------------------------

  void pause(String id) {
    final token = _tokens[id];
    if (token != null) {
      token.cancel(keep: true);
    } else if (_job(id)?.active ?? false) {
      _set(id, JobStatus.paused);
    }
    // Shown at once; the helper programs need a moment to stop.
    if (token != null) _set(id, JobStatus.paused);
  }

  /// Goes on with a paused or failed download, from where it stopped.
  void resume(String id) {
    final job = _job(id);
    if (job == null || (job.status != JobStatus.paused && job.status != JobStatus.failed)) return;
    _update(id, (j) => j.copyWith(status: JobStatus.queued, failure: () => null, sitePauses: 0));
    _pump();
  }

  void resumeAll() {
    for (final j in state) {
      if (j.status == JobStatus.paused) _update(j.id, (x) => x.copyWith(status: JobStatus.queued));
    }
    _pump();
  }

  void pauseAll() {
    for (final j in [...state]) {
      if (j.active) pause(j.id);
    }
  }

  /// Stops and deletes the unfinished part. Saved files are never touched.
  void cancel(String id) {
    _tokens[id]?.cancel();
    final run = _runs[id];
    _remove(id);
    unawaited(() async {
      await run; // let the helper programs stop first
      await _engine.discard(id);
    }());
  }

  void _remove(String id) {
    final reading = _readings.remove(id);
    if (reading != null) unawaited(_engine.forget(reading));
    if (!ref.mounted) return;
    state = [
      for (final j in state)
        if (j.id != id) j,
    ];
    ref.read(jobStoreProvider).save(state);
    _pump();
  }

  /// Takes the finished rows away; their files stay.
  void clearDone() {
    state = [
      for (final j in state)
        if (j.status != JobStatus.done) j,
    ];
  }

  /// The window is closing: everything stops but keeps what it has.
  Future<void> stopForExit() async {
    _closing = true;
    _early?.cancel();
    for (final token in _tokens.values) {
      token.cancel(keep: true);
    }
    ref.read(jobStoreProvider).save(state);
    await Future.wait(_runs.values.toList()).timeout(const Duration(seconds: 5), onTimeout: () => []);
    for (final reading in _readings.values) {
      await _engine.forget(reading);
    }
  }
}
