import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/download/pieces.dart';
import 'package:path/path.dart' as p;

const big = 5 * 1024 * 1024 + 7;

Map<String, Object?> file(String url, {int? size = big, String protocol = 'https'}) => {
  'format_id': '399',
  'url': url,
  'protocol': protocol,
  'filesize': size,
  'downloader_options': {'http_chunk_size': 10485760},
};

void main() {
  test('a big YouTube file: every byte in exactly one piece', () {
    final cut = inPieces(
      jsonEncode({
        'formats': [file('https://rr1.googlevideo.com/videoplayback?a=1')],
      }),
    )!;
    final f = ((jsonDecode(cut.json) as Map)['formats'] as List).single as Map;
    expect(f['protocol'], 'http_dash_segments');
    expect(f.containsKey('downloader_options'), isFalse);
    expect(f['url'], 'https://rr1.googlevideo.com/videoplayback?a=1'); // ffmpeg and the sizes still use it
    expect((f['fragments'] as List).map((x) => Uri.parse((x as Map)['url'] as String).queryParameters['range']), [
      '0-2097151',
      '2097152-4194303',
      '4194304-${big - 1}',
    ]);
    expect(cut.sizes, {big});
  });

  test('left as it is: other sites, small files, streams, unknown sizes', () {
    for (final f in [
      file('https://video.example.com/v?a=1'),
      file('https://notgooglevideo.com/v?a=1'),
      file('https://rr1.googlevideo.com/v?a=1', size: pieceBytes),
      file('https://rr1.googlevideo.com/v?a=1', size: null),
      file('https://rr1.googlevideo.com/v?a=1', protocol: 'm3u8_native'),
      file('https://rr1.googlevideo.com/v?a=1&range=0-9'),
    ]) {
      expect(
        inPieces(
          jsonEncode({
            'formats': [f],
          }),
        ),
        isNull,
        reason: '$f',
      );
    }
    expect(inPieces('{"_type": "playlist", "entries": []}'), isNull);
  });

  group('going on after a stop', () {
    late Directory work;
    late File part;
    late File note;
    setUp(() {
      work = Directory.systemTemp.createTempSync('micbol_pieces');
      part = File(p.join(work.path, 'a-399$pieceMark.mp4.part'));
      note = File(p.join(work.path, 'a-399$pieceMark.mp4.ytdl'));
    });
    tearDown(() => work.deleteSync(recursive: true));

    Future<int?> after(int length, String text) async {
      part.writeAsBytesSync(List.filled(length, 1));
      note.writeAsStringSync(text);
      await tidyPieces(work, {big});
      expect(part.existsSync(), note.existsSync());
      return part.existsSync() ? part.lengthSync() : null;
    }

    String counted(int n) => '{"downloader": {"current_fragment": {"index": $n}}}';

    test('the file always fits the number of counted pieces', () async {
      expect(await after(pieceBytes, counted(1)), pieceBytes);
      expect(await after(2 * pieceBytes, counted(1)), pieceBytes); // written, but not counted yet
      expect(await after(big, counted(3)), big); // the last piece is shorter
      expect(await after(100, counted(1)), isNull); // lost in a power cut
      expect(await after(100, counted(0)), isNull);
      expect(await after(pieceBytes, '{"down'), isNull);
    });

    test('a download from an older app goes on in one go', () async {
      expect(await startedInOneGo(Directory(p.join(work.path, 'none'))), isFalse);
      part.writeAsStringSync('x');
      expect(await startedInOneGo(work), isFalse);
      File(p.join(work.path, 'a-399.mp4.part')).writeAsStringSync('x');
      expect(await startedInOneGo(work), isTrue);
    });
  });
}
