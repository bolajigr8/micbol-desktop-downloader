// Updates yt-dlp for real, then saves a sound with the new one.
// Usage: dart run tool/try_update.dart <folder with the tools> <empty folder> <link>
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/download/wish.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:micbol_downloader/core/tools/ytdlp_update.dart';

Future<void> main(List<String> args) async {
  final tools = ToolPaths(args[0]);
  final updater = YtDlpUpdater(tools, Directory('${args[1]}/yt-dlp'));
  await updater.prepare();
  print('before: ${await updater.currentVersion()}');
  final clock = Stopwatch()..start();
  print('update: ${(await updater.update()).name} in ${clock.elapsed}');
  print('now: ${await updater.currentVersion()} ${tools.ytDlp}');
  final engine = DownloadEngine(tools: tools, workFolder: Directory('${args[1]}/work'));
  final reading = await engine.read(readLink(args[2])!, cancel: CancelToken());
  final saved = await engine.download(
    reading,
    optionFor(const Wish(kind: SaveKind.audio), reading.info)!,
    Directory('${args[1]}/saved'),
    id: 'dl-1',
    cancel: CancelToken(),
    onProgress: (_) {},
  );
  print('saved: ${saved.file.path} ${await saved.file.length()} bytes');
}
