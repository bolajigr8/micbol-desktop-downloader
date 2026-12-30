/// Reads a link and saves one choice, with the retries from failure.dart. No Flutter imports.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../tools/disk_space.dart';
import '../tools/tools_runner.dart';
import 'command_builder.dart';
import 'failure.dart';
import 'file_names.dart';
import 'media_info.dart';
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

class DownloadEngine {
  DownloadEngine({required this.tools, required this.workFolder, ToolsRunner? runner})
    : _runner = runner ?? ToolsRunner(tools, cacheFolder: p.join(workFolder.path, 'cache'));

  final ToolPaths tools;

  /// The app's own folder for unfinished downloads.
  final Directory workFolder;
  final ToolsRunner _runner;

  /// Unfinished downloads older than two days are given up.
  Future<void> cleanOldWork() async {
    if (!await workFolder.exists()) return;
    final old = DateTime.now().subtract(const Duration(days: 2));
    await for (final item in workFolder.list(followLinks: false)) {
      if (p.basename(item.path) == 'cache') continue;
      try {
        if ((await item.stat()).modified.isBefore(old)) await item.delete(recursive: true);
      } on FileSystemException {
        // in use: next time
      }
    }
  }

  Future<Reading> read(FoundLink link, {required CancelToken cancel}) async {
    _checkTools();
    final first = firstReadAttempts(link);
    var attempt = first.removeAt(0);
    while (true) {
      final result = await _run(infoArgs(link, wholeList: false, attempt: attempt), cancel);
      if (result.code == 0) {
        final info = await _parse(result.out);
        if (info != null && (first.isEmpty || info.isList || info.formats.isNotEmpty)) {
          await workFolder.create(recursive: true);
          final file = File(p.join(workFolder.path, 'info-${DateTime.now().microsecondsSinceEpoch}.json'));
          await file.writeAsString(result.out);
          return Reading(link, info, file);
        }
      }
      final kind = classifyFailure('failed', result.errors);
      if (first.isNotEmpty && (!kind.isFinal || kind == FailureKind.loginNeeded)) {
        attempt = first.removeAt(0);
        await _wait(attempt.wait, cancel);
        continue;
      }
      // No internet: say so at once (yt-dlp has already tried a few times).
      final next = kind == FailureKind.network || attempt.round >= 3 ? null : _next(attempt, kind, link);
      if (next == null) throw DownloadFailure(kind);
      attempt = next;
      await _wait(attempt.wait, cancel);
    }
  }

  /// Saves [option] into [saveFolder] and returns the file.
  Future<File> download(
    Reading reading,
    SaveOption option,
    Directory saveFolder, {
    required CancelToken cancel,
    required void Function(DownloadProgress) onProgress,
  }) async {
    _checkTools();
    await saveFolder.create(recursive: true);
    await workFolder.create(recursive: true);
    // Both drives: the work happens in the app's folder, the file ends up in the save folder.
    if (!fitsOnDisk(option, freeDiskBytes(workFolder.path)) || !fitsOnDisk(option, freeDiskBytes(saveFolder.path))) {
      throw const DownloadFailure(FailureKind.storageFull);
    }
    final link = reading.link;
    final key = workKeyOf('${link.url} ${option.label} ${option.formats} ${option.choice.phoneFriendly}');
    final work = Directory(p.join(workFolder.path, key));
    await work.create();
    var attempt = const Attempt();
    var useReading = reading.fresh && await reading.infoFile.exists();
    try {
      while (true) {
        final reader = ProgressReader(expectedBytes: option.downloadBytes);
        final result = await _run(
          [
            ...progressArgs,
            '-P',
            'home:${work.path}',
            if (useReading) ...['--load-info-json', reading.infoFile.path],
            ...downloadArgs(link, option.choice, attempt: attempt, formats: option.formats),
          ],
          cancel,
          onLine: (line) {
            final now = reader.read(line);
            if (now != null) onProgress(now);
          },
        );
        final file = reader.file == null ? null : File(reader.file!);
        if (file != null && p.isWithin(work.path, file.path) && await file.exists()) {
          try {
            final saved = await moveWithoutOverwriting(file, saveFolder, reading.info.title);
            await _delete(work);
            return saved;
          } on FileSystemException catch (e) {
            // 112 / 39: the disk is full.
            final full = e.osError?.errorCode == 112 || e.osError?.errorCode == 39;
            throw DownloadFailure(full ? FailureKind.storageFull : FailureKind.unknown);
          }
        }
        final kind = result.code == 0 ? FailureKind.nothing : classifyFailure('failed', result.errors);
        // The line dropped: the same file goes on where it stopped, without asking the site again.
        if (useReading && !kind.isFinal && kind != FailureKind.network) {
          useReading = false; // the saved addresses may be old: read the link again first
          continue;
        }
        final next = _next(attempt, kind, link);
        if (next == null) throw DownloadFailure(kind);
        attempt = next;
        await _wait(attempt.wait, cancel);
      }
    } on DownloadFailure catch (e) {
      // After a failure the unfinished part is kept, so "Try again" goes on from there.
      if (e.kind == FailureKind.cancelled) await _delete(work);
      rethrow;
    }
  }

  Future<void> forget(Reading reading) => _delete(reading.infoFile);

  void _checkTools() {
    if (!tools.complete) throw const DownloadFailure(FailureKind.notReady);
  }

  Future<RunResult> _run(List<String> args, CancelToken cancel, {void Function(String)? onLine}) async {
    final RunResult result;
    try {
      result = await _runner.run(args, cancel: cancel, onLine: onLine);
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
