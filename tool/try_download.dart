// Tries the real engine without the app window (needs internet and tools/).
// Usage: dart run tool/try_download.dart <link> <folder> [fast|everywhere|m4a|mp3|list|cancel] [size]
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';

import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/tools/disk_space.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';

Future<void> main(List<String> args) async {
  final folder = Directory(args[1]);
  final mode = args.length > 2 ? args[2] : 'list';
  final size = args.length > 3 ? int.parse(args[3]) : 360;
  final engine = DownloadEngine(
    tools: ToolPaths('${Directory.current.path}\\tools'),
    workFolder: Directory('${folder.path}\\work'),
  );
  final clock = Stopwatch()..start();
  try {
    final reading = await engine.read(firstLink(args[0])!, cancel: CancelToken());
    print('read in ${clock.elapsed} "${reading.info.title}" free ${sizeLabel(freeDiskBytes(folder.path) ?? 0)}');
    final options = saveOptions(reading.info, playsEverywhere: mode == 'everywhere');
    for (final o in options) {
      print('  ${o.label}: ${o.formats} ${o.fileBytes == null ? '?' : sizeLabel(o.fileBytes!)}');
    }
    if (mode == 'list') return;
    final option = switch (mode) {
      'm4a' => options.firstWhere((o) => o.label.contains('M4A')),
      'mp3' => options.firstWhere((o) => o.label.contains('MP3')),
      _ => recommendedOption(options, sound: false, size: size)!,
    };
    clock.reset();
    final cancel = CancelToken();
    if (mode == 'cancel') Timer(const Duration(seconds: 6), cancel.cancel);
    var updates = 0;
    final file = await engine.download(
      reading,
      option,
      Directory('${folder.path}\\saved'),
      cancel: cancel,
      onProgress: (now) {
        if (updates++ % 20 == 0 || now.finishing) {
          print(
            '  ${((now.fraction ?? 0) * 100).round()}% ${now.speed?.round()} B/s left ${now.left} ${now.finishing}',
          );
        }
      },
    );
    print('SAVED in ${clock.elapsed}: ${file.path} ${sizeLabel(await file.length())}');
  } on DownloadFailure catch (e) {
    print('STOPPED after ${clock.elapsed}: ${e.kind.name}');
  }
}
