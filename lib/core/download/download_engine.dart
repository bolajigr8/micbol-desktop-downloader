/// Reads a link and saves one choice, with the retries from failure.dart. No Flutter imports.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../tools/disk_space.dart';
import '../tools/tools_runner.dart';
import 'command_builder.dart';
import 'download_choice.dart';
import 'failure.dart';
import 'file_names.dart';
import 'media_info.dart';
import 'pieces.dart';
import 'progress.dart';
import 'save_options.dart';
import 'sites.dart';

class DownloadFailure implements Exception {
  const DownloadFailure(this.kind);

  final FailureKind kind;

  @override
  String toString() => 'DownloadFailure(${kind.name})';
}

/// What a link holds. [infoFile] is yt-dlp's own answer: the download uses it, so the link isn't read twice.
class Reading {
  Reading(this.link, this.info, this.infoFile) : at = DateTime.now();

  final FoundLink link;
  final MediaInfo info;
  final File infoFile;
  final DateTime at;

  /// The addresses inside stop working after some hours.
  bool get fresh => DateTime.now().difference(at) < const Duration(hours: 2);
}

/// The ways a link is read before the retry ladder starts. YouTube has a light way (its "visionos" client) that needs
/// no deno and answers in about half the time; when it is refused, the full way, then the light one again (YouTube
/// often says no once and yes a moment later).
List<Attempt> firstReadAttempts(FoundLink link) => link.site.id == SiteId.youtube
    ? [
        const Attempt(youtubeClients: 'visionos'),
        const Attempt(),
        const Attempt(youtubeClients: 'visionos', wait: Duration(seconds: 3)),
      ]
    : [const Attempt()];

/// Kept free on the drive.
const int _reserveBytes = 500 * 1024 * 1024;

/// Room needed to save [option]: picture and sound are joined into a second file before the first ones go.
bool fitsOnDisk(SaveOption option, int? freeBytes) =>
    freeBytes == null || (option.downloadBytes ?? 0) * 2 + _reserveBytes <= freeBytes;

class SavedFile {
  const SavedFile(this.file, {this.withoutSubtitles = false});

  final File file;

  /// Subtitles were asked for, but the site didn't give them.
  final bool withoutSubtitles;
}

/// Notices when nothing comes any more: asks if the site can be reached, and stops a run that hangs.
class _LineWatch {
  _LineWatch(this._online, this._onWaiting, this._cancel) {
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _look());
    unawaited(
      _cancel.whenCancelled.then((_) {
        stop.cancel();
      }),
    );
  }

  final Future<bool> Function() _online;
  final void Function(bool)? _onWaiting;
  final CancelToken _cancel;

  /// Ends the run (also when the person cancels).
  final CancelToken stop = CancelToken();
  late final Timer _timer;
  final Stopwatch _quiet = Stopwatch()..start();
  bool _finishing = false;
  bool _waiting = false;
  bool _closed = false;

  bool get stopped => stop.cancelled && !_cancel.cancelled;

  void moved({required bool finishing}) {
    _quiet.reset();
    _finishing = finishing;
    if (_waiting) {
      _waiting = false;
      _onWaiting?.call(false);
    }
  }

  Future<void> _look() async {
    if (_finishing || _quiet.elapsed.inSeconds < 10) return;
    if (_quiet.elapsed.inSeconds > 180) return stop.cancel();
    final online = await _online();
    if (_closed || _quiet.elapsed.inSeconds < 10 || online == !_waiting) return;
    _waiting = !online;
    _onWaiting?.call(_waiting);
  }

  void close() {
    _closed = true;
    _timer.cancel();
  }
}

/// Can the site be reached? Only the site of the link itself is asked (CLAUDE.md rule 7).
Future<bool> siteReachable(FoundLink link) async {
  try {
    final socket = await Socket.connect(Uri.parse(link.url).host, 443, timeout: const Duration(seconds: 6));
    socket.destroy();
    return true;
  } on SocketException {
    return false;
  }
}

class DownloadEngine {
  DownloadEngine({
    required this.tools,
    required this.workFolder,
    ToolsRunner? runner,
    Future<bool> Function(FoundLink link)? online,
  }) : _runner = runner ?? ToolsRunner(tools, cacheFolder: p.join(workFolder.path, 'cache')),
       _online = online ?? siteReachable;

  final ToolPaths tools;

  /// The app's own folder for unfinished downloads.
  final Directory workFolder;
  final ToolsRunner _runner;
  final Future<bool> Function(FoundLink link) _online;

  /// Removes unfinished downloads that are not in the list any more ([keep] = ids) and old answers.
  Future<void> cleanOldWork(Set<String> keep) async {
    if (!await workFolder.exists()) return;
    final old = DateTime.now().subtract(const Duration(days: 1));
    await for (final item in workFolder.list(followLinks: false)) {
      final name = p.basename(item.path);
      if (name == 'cache' || keep.contains(name)) continue;
      if (item is File && !name.startsWith('info-')) continue; // the list itself
      try {
        if ((await item.stat()).modified.isBefore(old)) await item.delete(recursive: true);
      } on FileSystemException {
        // in use: next time
      }
    }
  }

  Future<Reading> read(FoundLink link, {required CancelToken cancel, bool wholeList = false}) async {
    _checkTools();
    final first = firstReadAttempts(link);
    var attempt = first.removeAt(0);
    while (true) {
      final result = await _run(infoArgs(link, wholeList: wholeList, attempt: attempt), cancel);
      if (result.code == 0) {
        final info = await _parse(result.out);
        if (info != null && (first.isEmpty || info.isList || info.formats.isNotEmpty)) {
          await workFolder.create(recursive: true);
          final file = File(p.join(workFolder.path, 'info-${DateTime.now().microsecondsSinceEpoch}.json'));
          await file.writeAsString(result.out);
          return Reading(link, info, file);
        }
      }
      var kind = classifyFailure('failed', result.errors);
      if (!kind.isFinal && kind != FailureKind.network && !await _online(link)) kind = FailureKind.network;
      // No internet: say so at once (yt-dlp has already tried a few times).
      if (kind == FailureKind.network) throw DownloadFailure(kind);
      if (first.isNotEmpty && (!kind.isFinal || kind == FailureKind.loginNeeded)) {
        attempt = first.removeAt(0);
        await _wait(attempt.wait, cancel);
        continue;
      }
      final next = attempt.round >= 3 ? null : _next(attempt, kind, link);
      if (next == null) throw DownloadFailure(kind);
      attempt = next;
      await _wait(attempt.wait, cancel);
    }
  }

  /// Saves [option] into [saveFolder]. [id] names the folder of the unfinished files: the same id goes on where it
  /// stopped. [onWaiting] tells when the internet is gone and when it is back.
  Future<SavedFile> download(
    Reading reading,
    SaveOption option,
    Directory saveFolder, {
    required String id,
    required CancelToken cancel,
    required void Function(DownloadProgress) onProgress,
    void Function(bool waiting)? onWaiting,
    String nameStart = '',
    String nameEnd = '',
  }) async {
    _checkTools();
    try {
      await saveFolder.create(recursive: true);
    } on FileSystemException {
      throw const DownloadFailure(FailureKind.folderMissing); // e.g. a USB stick that was taken out
    }
    // Both drives: the work happens in the app's folder, the file ends up in the save folder.
    final work = _workOf(id);
    await work.create(recursive: true);
    if (!fitsOnDisk(option, freeDiskBytes(workFolder.path)) || !fitsOnDisk(option, freeDiskBytes(saveFolder.path))) {
      throw const DownloadFailure(FailureKind.storageFull);
    }
    final link = reading.link;
    var attempt = const Attempt();
    var useReading = reading.fresh && await reading.infoFile.exists();
    // A part of a video is fetched by ffmpeg, which goes straight to the right place.
    final whole = !option.choice.isPart && !await startedInOneGo(work);
    var pieces = useReading && whole ? await _inPieces(reading.infoFile, work) : null;
    var readAgainAt = -1;
    var mostBytes = 0;
    var stuck = 0;
    try {
      while (true) {
        final reader = ProgressReader(expectedBytes: option.downloadBytes, partSeconds: option.partSeconds);
        final watch = _LineWatch(() => _online(link), onWaiting, cancel);
        final RunResult result;
        if (pieces != null) await tidyPieces(work, pieces.sizes);
        try {
          result = await _run(
            [
              ...progressArgs,
              '-P',
              'home:${work.path}',
              if (useReading) ...['--load-info-json', (pieces?.file ?? reading.infoFile).path],
              ...downloadArgs(
                link,
                option.choice,
                attempt: attempt,
                formats: option.formats,
                // The format is in the name: another file can never be glued to the unfinished one.
                extra: [
                  '-o',
                  '%(id).60B-%(format_id).40B${pieces == null ? '' : pieceMark}.%(ext)s',
                  if (option.mp4) ...['--merge-output-format', 'mp4'],
                ],
              ),
            ],
            cancel,
            stop: watch.stop,
            onLine: (line) {
              final now = reader.read(line);
              if (now == null) return;
              watch.moved(finishing: now.finishing);
              if (now.bytes > mostBytes) {
                mostBytes = now.bytes;
                stuck = 0;
              }
              onProgress(now);
            },
          );
        } finally {
          watch.close();
        }
        final file = reader.file == null ? null : File(reader.file!);
        if (file != null && p.isWithin(work.path, file.path) && await file.exists()) {
          try {
            final saved = await moveWithoutOverwriting(
              file,
              saveFolder,
              reading.info.title,
              start: nameStart,
              end: nameEnd,
            );
            await _delete(work);
            return SavedFile(saved, withoutSubtitles: attempt.noSubtitles && option.choice.subtitles != Subtitles.off);
          } on FileSystemException catch (e) {
            // 112 / 39: the disk is full.
            final full = e.osError?.errorCode == 112 || e.osError?.errorCode == 39;
            throw DownloadFailure(full ? FailureKind.storageFull : FailureKind.unknown);
          }
        }
        var kind = result.code == 0 ? FailureKind.nothing : classifyFailure('failed', result.errors);
        // Without internet every step fails in its own words: it is the line, not the site.
        if (watch.stopped || (!kind.isFinal && kind != FailureKind.network && !await _online(link))) {
          kind = FailureKind.network;
        }
        if (kind == FailureKind.network) {
          // Goes on with the same file. Gives up only when the site can be reached but nothing comes, many times.
          onWaiting?.call(true);
          final wasOnline = await _online(link);
          if (wasOnline && ++stuck > 8) throw DownloadFailure(kind);
          if (stuck == 4) attempt = attempt.next(ipv4: true);
          await _wait(Duration(seconds: wasOnline ? 3 * stuck : 2), cancel);
          await waitForSite(link, cancel: cancel);
          onWaiting?.call(false);
          continue;
        }
        final extras = const {
          FailureKind.subtitles,
          FailureKind.thumbnail,
          FailureKind.mergeFailed,
          FailureKind.storageFull,
        }.contains(kind);
        if (pieces != null && !kind.isFinal && !extras && mostBytes > readAgainAt) {
          // The addresses stopped working (they are made for one internet address and some hours): new ones, and the
          // same pieces go on. Asked again only when something came in since the last time.
          readAgainAt = mostBytes;
          final again = await _readAgain(link, cancel);
          final next = again == null ? null : await _inPieces(again.infoFile, work);
          if (again != null) await forget(again);
          if (next != null) {
            pieces = next;
            continue;
          }
        }
        if (!extras) pieces = null;
        if (useReading && !kind.isFinal && !extras) {
          useReading = false; // the saved addresses may be old: read the link again first
          continue;
        }
        final next = _next(attempt, kind, link);
        if (next == null) throw DownloadFailure(kind);
        attempt = next;
        await _wait(attempt.wait, cancel);
      }
    } on DownloadFailure catch (e) {
      // Only Cancel deletes the unfinished part; after a failure or a pause it goes on from there.
      if (e.kind == FailureKind.cancelled && !cancel.keep) await _delete(work);
      rethrow;
    }
  }

  Future<({File file, Set<int> sizes})?> _inPieces(File answer, Directory work) async {
    final target = File(p.join(work.path, 'pieces.json'));
    final sizes = await _writePieces(answer.path, target.path);
    return sizes == null ? null : (file: target, sizes: sizes);
  }

  /// Null when it didn't work: the usual next steps follow.
  Future<Reading?> _readAgain(FoundLink link, CancelToken cancel) async {
    try {
      return await read(link, cancel: cancel);
    } on DownloadFailure catch (e) {
      if (e.kind == FailureKind.cancelled) rethrow;
      return null;
    }
  }

  /// Comes back when the site of [link] can be reached (however long it takes).
  Future<void> waitForSite(FoundLink link, {required CancelToken cancel}) async {
    var pause = 3;
    while (!await _online(link)) {
      await _wait(Duration(seconds: pause), cancel);
      if (pause < 10) pause++;
    }
    if (cancel.cancelled) throw const DownloadFailure(FailureKind.cancelled);
  }

  Directory _workOf(String id) => Directory(p.join(workFolder.path, id));

  /// Deletes what was downloaded for [id].
  Future<void> discard(String id) => _delete(_workOf(id));

  Future<void> forget(Reading reading) => _delete(reading.infoFile);

  void _checkTools() {
    if (!tools.complete) throw const DownloadFailure(FailureKind.notReady);
  }

  Future<RunResult> _run(
    List<String> args,
    CancelToken cancel, {
    CancelToken? stop,
    void Function(String)? onLine,
  }) async {
    final RunResult result;
    try {
      result = await _runner.run(args, cancel: stop ?? cancel, onLine: onLine);
    } on ProcessException {
      throw const DownloadFailure(FailureKind.notReady); // e.g. removed by an antivirus
    }
    if (cancel.cancelled) throw const DownloadFailure(FailureKind.cancelled);
    return result;
  }

  Attempt? _next(Attempt attempt, FailureKind kind, FoundLink link) =>
      nextAttempt(attempt, kind, youtube: link.site.id == SiteId.youtube, vimeo: link.site.id == SiteId.vimeo);

  Future<void> _wait(Duration time, CancelToken cancel) async {
    if (time > Duration.zero) await Future.any([Future<void>.delayed(time), cancel.whenCancelled]);
    if (cancel.cancelled) throw const DownloadFailure(FailureKind.cancelled);
  }

  /// Only ever called for files the app made in [workFolder]. Windows may hold a file for a moment after a stop.
  Future<void> _delete(FileSystemEntity item) async {
    if (!p.isWithin(workFolder.path, item.path)) return;
    for (var i = 0; i < 10; i++) {
      try {
        if (await item.exists()) await item.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
  }
}

/// Outside the class, so only the text goes to the other isolate.
Future<MediaInfo?> _parse(String out) => Isolate.run(() => MediaInfo.tryParse(out));

Future<Set<int>?> _writePieces(String from, String to) => Isolate.run(() async {
  final cut = inPieces(await File(from).readAsString());
  if (cut != null) await File(to).writeAsString(cut.json);
  return cut?.sizes;
});
