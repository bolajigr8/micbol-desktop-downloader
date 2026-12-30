import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/download/advice.dart';
import '../../core/download/download_choice.dart';
import '../../core/download/download_engine.dart';
import '../../core/download/failure.dart';
import '../../core/download/media_info.dart';
import '../../core/download/progress.dart';
import '../../core/download/save_options.dart';
import '../../core/download/sites.dart';
import '../../core/tools/disk_space.dart';
import '../../core/tools/tools_runner.dart';

final engineProvider = FutureProvider<DownloadEngine>((ref) async {
  final cache = await getApplicationCacheDirectory();
  final engine = DownloadEngine(tools: ToolPaths.find(), workFolder: Directory(p.join(cache.path, 'work')));
  unawaited(engine.cleanOldWork());
  return engine;
});

final saveFolderProvider = FutureProvider<Directory>((ref) async {
  final downloads = await getDownloadsDirectory();
  final base = downloads?.path ?? p.join(Platform.environment['USERPROFILE'] ?? r'C:\', 'Downloads');
  return Directory(p.join(base, 'MICBOL Downloader'));
});

enum Stage { empty, reading, choosing, downloading, done, failed }

class DownloadState {
  const DownloadState({
    this.stage = Stage.empty,
    this.link,
    this.info,
    this.playsEverywhere = false,
    this.options = const [],
    this.selected,
    this.recommended,
    this.reasons = const [],
    this.progress,
    this.file,
    this.failure,
    this.isListLink = false,
  });

  final Stage stage;
  final FoundLink? link;
  final MediaInfo? info;

  /// false = Fast (the normal choice, P-9).
  final bool playsEverywhere;
  final List<SaveOption> options;

  /// Labels, so the choice stays when switching Fast / Plays everywhere.
  final String? selected;
  final String? recommended;
  final List<AdviceReason> reasons;
  final DownloadProgress? progress;
  final File? file;
  final FailureKind? failure;

  /// A whole playlist or channel (stage D2).
  final bool isListLink;

  SaveOption? get option => options.where((o) => o.label == selected).firstOrNull;

  /// [progress], [file] and [failure] belong to one stage only: left out means gone.
  DownloadState copyWith({
    Stage? stage,
    MediaInfo? info,
    bool? playsEverywhere,
    List<SaveOption>? options,
    String? selected,
    String? recommended,
    List<AdviceReason>? reasons,
    DownloadProgress? progress,
    File? file,
    FailureKind? failure,
  }) => DownloadState(
    stage: stage ?? this.stage,
    link: link,
    info: info ?? this.info,
    playsEverywhere: playsEverywhere ?? this.playsEverywhere,
    options: options ?? this.options,
    selected: selected ?? this.selected,
    recommended: recommended ?? this.recommended,
    reasons: reasons ?? this.reasons,
    progress: progress,
    file: file,
    failure: failure,
    isListLink: isListLink,
  );
}

final downloadProvider = NotifierProvider<DownloadController, DownloadState>(DownloadController.new);

class DownloadController extends Notifier<DownloadState> {
  CancelToken? _cancel;
  Reading? _reading;
  Future<void> _job = Future.value();

  @override
  DownloadState build() => const DownloadState();

  bool get busy => state.stage == Stage.downloading;

  /// Text was pasted or typed: starts reading at once when it holds a (new) link.
  void setText(String text) {
    if (busy) return;
    final link = firstLink(text);
    if (link == null) {
      if (state.stage != Stage.empty) _reset(DownloadState(playsEverywhere: state.playsEverywhere));
      return;
    }
    if (link.url == state.link?.url && state.stage != Stage.failed) return;
    _start(link);
  }

  void _start(FoundLink link) {
    if (link.kind == LinkKind.playlist || link.kind == LinkKind.channel) {
      _reset(DownloadState(stage: Stage.failed, link: link, playsEverywhere: state.playsEverywhere, isListLink: true));
      return;
    }
    _reset(DownloadState(stage: Stage.reading, link: link, playsEverywhere: state.playsEverywhere));
    _job = _read(link, _cancel = CancelToken());
  }

  void _reset(DownloadState next) {
    _cancel?.cancel();
    _cancel = null;
    final old = _reading;
    _reading = null;
    if (old != null) unawaited(ref.read(engineProvider.future).then((e) => e.forget(old)));
    state = next;
  }

  Future<void> _read(FoundLink link, CancelToken cancel) async {
    try {
      final engine = await ref.read(engineProvider.future);
      final reading = await engine.read(link, cancel: cancel);
      if (!ref.mounted || cancel.cancelled) return unawaited(engine.forget(reading));
      if (reading.info.live == LiveState.live) throw const DownloadFailure(FailureKind.live);
      if (reading.info.live == LiveState.upcoming) throw const DownloadFailure(FailureKind.upcoming);
      if (reading.info.isList) throw const DownloadFailure(FailureKind.unsupported);
      _reading = reading;
      _showOptions(reading);
    } on DownloadFailure catch (e) {
      if (ref.mounted && !cancel.cancelled) state = state.copyWith(stage: Stage.failed, failure: e.kind);
    } on Object {
      if (ref.mounted && !cancel.cancelled) state = state.copyWith(stage: Stage.failed, failure: FailureKind.unknown);
    }
  }

  void _showOptions(Reading reading) {
    final advice = recommend(
      reading.info,
      reading.link.site,
      network: Network.wifi,
      freeBytes: freeDiskBytes(Directory.systemTemp.path) ?? 1 << 50,
      base: DownloadChoice(phoneFriendly: state.playsEverywhere),
    );
    final options = saveOptions(reading.info, playsEverywhere: state.playsEverywhere);
    final best = recommendedOption(
      options,
      sound: advice.choice.kind == SaveKind.audio,
      size: advice.choice.quality.height,
    );
    state = state.copyWith(
      stage: Stage.choosing,
      info: reading.info,
      options: options,
      selected: best?.label,
      recommended: best?.label,
      reasons: advice.reasons,
    );
  }

  void select(SaveOption option) {
    if (state.stage == Stage.choosing) state = state.copyWith(selected: option.label);
  }

  void setPlaysEverywhere(bool value) {
    final reading = _reading;
    if (state.stage != Stage.choosing || reading == null) return;
    final wanted = state.selected;
    state = state.copyWith(playsEverywhere: value);
    _showOptions(reading);
    if (state.options.any((o) => o.label == wanted)) state = state.copyWith(selected: wanted);
  }

  void download() {
    final reading = _reading;
    final option = state.option;
    if (busy || reading == null || option == null) return;
    state = state.copyWith(stage: Stage.downloading);
    _job = _download(reading, option, _cancel = CancelToken());
  }

  Future<void> _download(Reading reading, SaveOption option, CancelToken cancel) async {
    try {
      final engine = await ref.read(engineProvider.future);
      final folder = await ref.read(saveFolderProvider.future);
      final file = await engine.download(
        reading,
        option,
        folder,
        cancel: cancel,
        onProgress: (now) {
          if (ref.mounted && !cancel.cancelled) state = state.copyWith(progress: now);
        },
      );
      if (ref.mounted) state = state.copyWith(stage: Stage.done, file: file);
    } on DownloadFailure catch (e) {
      if (!ref.mounted) return;
      // Stopped by the person: back to the choices.
      state = e.kind == FailureKind.cancelled
          ? state.copyWith(stage: Stage.choosing)
          : state.copyWith(stage: Stage.failed, failure: e.kind);
    } on Object {
      if (ref.mounted) state = state.copyWith(stage: Stage.failed, failure: FailureKind.unknown);
    }
  }

  void stop() => _cancel?.cancel();

  /// After a failure: goes on with the download, or reads the link again.
  void retry() {
    final link = state.link;
    if (_reading != null && state.option != null) {
      download();
    } else if (link != null) {
      _start(link);
    }
  }

  /// Back to the choices (another size), after saving or a failure.
  void chooseAgain() {
    if (_reading != null && !busy) state = state.copyWith(stage: Stage.choosing);
  }

  /// The window is closing: stops the helper programs first, so nothing goes on unseen.
  Future<void> stopForExit() async {
    _cancel?.cancel();
    await _job.timeout(const Duration(seconds: 5), onTimeout: () {});
    // The saved answer holds the person's link: it goes too.
    final reading = _reading;
    if (reading != null) await (await ref.read(engineProvider.future)).forget(reading);
  }

  Future<void> openFolder() async => _explorer(['/select,', state.file!.path]);
  Future<void> play() async => _explorer([state.file!.path]);

  Future<void> _explorer(List<String> args) async {
    final windows = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    try {
      await Process.start(p.join(windows, 'explorer.exe'), args, mode: ProcessStartMode.detached);
    } on ProcessException {
      // Explorer didn't open: the file's place is shown on the screen.
    }
  }
}
