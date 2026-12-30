import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/download/command_builder.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/file_names.dart';
import 'package:micbol_downloader/core/download/progress.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/tools/disk_space.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:path/path.dart' as p;

void main() {
  test('file names Windows accepts', () {
    expect(cleanFileName('What? A: "test" <1/2>'), 'What A test 1 2');
    expect(cleanFileName('..hidden. '), 'hidden');
    expect(cleanFileName('CON'), '_CON');
    expect(cleanFileName('com1.txt'), '_com1.txt');
    expect(cleanFileName('  ?? '), 'Video');
    expect(cleanFileName('Ẹ káàárọ̀ 🎵'), 'Ẹ káàárọ̀ 🎵');
    expect(cleanFileName('🎵' * 100), '🎵' * 80);
  });

  test('never overwrites: the second file gets (2)', () async {
    final dir = await Directory.systemTemp.createTemp('micbol_test');
    addTearDown(() => dir.delete(recursive: true));
    final out = Directory(p.join(dir.path, 'out'));
    Future<File> move(String text) async {
      final f = await File(p.join(dir.path, 'x.mp4')).writeAsString(text);
      return moveWithoutOverwriting(f, out, 'My: video 🎵');
    }

    expect(p.basename((await move('one')).path), 'My video 🎵.mp4');
    final second = await move('two');
    expect(p.basename(second.path), 'My video 🎵 (2).mp4');
    expect(await second.readAsString(), 'two');
    expect(await File(p.join(out.path, 'My video 🎵.mp4')).readAsString(), 'one');
    expect(await File(p.join(dir.path, 'x.mp4')).exists(), isFalse);
  });

  test('progress: picture and sound are one bar', () {
    final r = ProgressReader(expectedBytes: 1000);
    expect(r.read('[youtube] MBPROGRESS|x'), isNull);
    expect(r.read('MBPROGRESS|399|downloading|450|900|NA|100.0')!.fraction, 0.45);
    r.read('MBPROGRESS|399|finished|900|900|NA|NA');
    final now = r.read('MBPROGRESS|140|downloading|50|100|NA|100')!;
    expect(now.fraction, 0.95);
    expect(now.left, const Duration(seconds: 1));
    expect(r.read('MBWORK|started')!.finishing, isTrue);
    expect(r.read(r'MBFILE|C:\work\a b.mp4'), isNull);
    expect(r.file, r'C:\work\a b.mp4');
  });

  test('progress without any size: no made-up percentage', () {
    final now = ProgressReader().read('MBPROGRESS|0|downloading|500|NA|NA|NA')!;
    expect(now.bytes, 500);
    expect(ProgressReader().read('MBPROGRESS|0|downloading|NA|NA|NA|NA')!.fraction, isNull);
  });

  test('free disk space, and room for joining', () {
    if (Platform.isWindows) {
      expect(freeDiskBytes(Directory.systemTemp.path), greaterThan(0));
      expect(freeDiskBytes(r'Q:\not\here'), isNull);
    }
    const big = SaveOption(label: 'x', choice: DownloadChoice(), downloadBytes: 1000000000);
    expect(fitsOnDisk(big, 2000000000), isFalse);
    expect(fitsOnDisk(big, 3000000000), isTrue);
    expect(fitsOnDisk(big, null), isTrue);
  });

  test('YouTube is read the light way first, then the full way; other sites the normal way', () {
    final youtube = firstReadAttempts(readLink('https://youtu.be/a')!);
    expect(youtube.map((a) => a.youtubeClients), ['visionos', null, 'visionos']);
    expect(
      infoArgs(readLink('https://youtu.be/a')!, wholeList: false, attempt: youtube.first),
      contains('youtube:player_client=visionos'),
    );
    expect(firstReadAttempts(readLink('https://vimeo.com/1')!), hasLength(1));
  });

  test('the tools folder: beside the app, or the project while developing', () {
    expect(ToolPaths.find(programPath: r'C:\Apps\MD\md.exe').folder, r'C:\Apps\MD\tools');
    expect(ToolPaths.find(programPath: r'C:\proj\build\windows\x64\runner\Release\md.exe').folder, r'C:\proj\tools');
  });
}
