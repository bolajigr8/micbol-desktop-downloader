// Tries the real engine without the app window (needs internet and tools/).
// Usage: dart run tool/try_download.dart <link> <folder> [fast|everywhere|m4a|mp3|list|pause] [size] [from-to] [language]
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';

import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/download/wish.dart';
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
    final times = args.length > 4 && args[4].contains('-') ? args[4].split('-') : null;
    final wish = Wish(
      kind: mode == 'm4a' || mode == 'mp3' ? SaveKind.audio : SaveKind.video,
      audioFormat: mode == 'mp3' ? AudioFormat.mp3 : AudioFormat.m4a,
      playsEverywhere: mode == 'everywhere',
      size: size,
      from: times == null ? null : parseClock(times[0]),
      to: times == null ? null : parseClock(times[1]),
      subtitles: args.length > 5 ? args[5] : null,
    );
    final option = optionFor(wish, reading.info)!;
    print('taking ${option.formats} subtitles ${option.choice.subtitles.name} ${option.choice.subtitleLangs}');
    clock.reset();
    final cancel = CancelToken();
    if (mode == 'pause') Timer(const Duration(seconds: 8), () => cancel.cancel(keep: true));
    var updates = 0;
    final saved = await engine.download(
      reading,
      option,
      Directory('${folder.path}\\saved'),
      id: 'dl-1',
      cancel: cancel,
      nameEnd: wish.nameEnd,
      onWaiting: (w) => print('  waiting for internet: $w'),
      onProgress: (now) {
        if (updates++ % 20 == 0 || now.finishing) {
          print(
            '  ${((now.fraction ?? 0) * 100).round()}% ${now.speed?.round()} B/s left ${now.left} ${now.finishing}',
          );
        }
      },
    );
    print(
      'SAVED in ${clock.elapsed}: ${saved.file.path} ${sizeLabel(await saved.file.length())} '
      'without subtitles: ${saved.withoutSubtitles}',
    );
  } on DownloadFailure catch (e) {
    print('STOPPED after ${clock.elapsed}: ${e.kind.name}');
  }
}
