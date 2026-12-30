import 'dart:async';
import 'dart:io';

import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/progress.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';

/// One download the pretend engine was asked for; the test ends it.
class FakeSave {
  FakeSave(this.id, this.reading, this.option, this.folder, this.start, this.onProgress, this.onWaiting);

  final String id;
  final Reading reading;
  final SaveOption option;
  final Directory folder;
  final String start;
  final void Function(DownloadProgress) onProgress;
  final void Function(bool)? onWaiting;
  final Completer<SavedFile> end = Completer<SavedFile>();

  void finish({bool withoutSubtitles = false}) =>
      end.complete(SavedFile(File('${folder.path}\\${reading.info.title}.mp4'), withoutSubtitles: withoutSubtitles));
  void fail(FailureKind kind) => end.completeError(DownloadFailure(kind));
}

/// Pretends to be the engine; the test decides when things happen.
class FakeEngine implements DownloadEngine {
  FakeEngine(this.answer);

  /// What a link holds.
  MediaInfo Function(FoundLink link, {required bool wholeList}) answer;
  FailureKind? readFails;
  final List<String> reads = [];
  final List<FakeSave> saves = [];
  final List<String> discarded = [];
  int forgotten = 0;
  Completer<void>? site;

  FakeSave saveOf(String title) => saves.lastWhere((s) => s.reading.info.title == title);

  @override
  Future<Reading> read(FoundLink link, {required CancelToken cancel, bool wholeList = false}) async {
    reads.add(link.url);
    if (readFails != null) throw DownloadFailure(readFails!);
    return Reading(link, answer(link, wholeList: wholeList), File('none.json'));
  }

  @override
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
  }) {
    final save = FakeSave(id, reading, option, saveFolder, nameStart, onProgress, onWaiting);
    saves.add(save);
    unawaited(
      cancel.whenCancelled.then((_) {
        if (!save.end.isCompleted) save.fail(FailureKind.cancelled);
      }),
    );
    return save.end.future;
  }

  @override
  Future<void> waitForSite(FoundLink link, {required CancelToken cancel}) => (site ??= Completer<void>()).future;

  @override
  Future<void> discard(String id) async => discarded.add(id);

  @override
  Future<void> forget(Reading reading) async => forgotten++;

  @override
  Future<void> cleanOldWork(Set<String> keep) async {}

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
