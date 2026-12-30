/// Big YouTube files in pieces, several at a time. Pure Dart (unit-tested).
///
/// yt-dlp gets such a file over one connection, and on a line that loses packets one connection is slow. Told that the
/// file is made of pieces, it gets four at once (--concurrent-fragments): about twice as fast, measured 2026-12-31.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Small, so a pause or a drop loses little. Never change it without changing [pieceMark]: unfinished downloads
/// count in pieces of this size.
const int pieceBytes = 2 * 1024 * 1024;

/// In the name of files made of pieces: they are never mixed with files that came in one go.
const String pieceMark = '-2m';

/// yt-dlp's answer with its big YouTube files cut in pieces, and the sizes of those files. Null: nothing to cut.
({String json, Set<int> sizes})? inPieces(String answer) {
  final Object? info = jsonDecode(answer);
  if (info is! Map || info['formats'] is! List) return null;
  final sizes = <int>{};
  for (final f in info['formats'] as List) {
    if (f is! Map) continue;
    final url = f['url'];
    final size = f['filesize'];
    if (url is! String || size is! int || size <= pieceBytes || f['protocol'] != 'https') continue;
    final address = Uri.tryParse(url);
    if (address == null || !address.host.endsWith('.googlevideo.com') || !address.hasQuery) continue;
    if (address.queryParameters.containsKey('range')) continue;
    f['protocol'] = 'http_dash_segments';
    f.remove('downloader_options');
    f['fragments'] = [
      for (var from = 0; from < size; from += pieceBytes)
        {'url': '$url&range=$from-${(from + pieceBytes < size ? from + pieceBytes : size) - 1}'},
    ];
    sizes.add(size);
  }
  return sizes.isEmpty ? null : (json: jsonEncode(info), sizes: sizes);
}

/// True when [work] holds a file that was started in one go: it goes on that way.
Future<bool> startedInOneGo(Directory work) async =>
    await work.exists() &&
    await work.list().any((f) => p.extension(f.path) == '.part' && !p.basename(f.path).contains(pieceMark));

/// Before going on: yt-dlp keeps the number of finished pieces beside the file. A stop between the two writes would
/// put a piece in twice, so the file is cut back to what was counted; when too much is missing it starts again.
Future<void> tidyPieces(Directory work, Set<int> sizes) async {
  await for (final note in work.list()) {
    if (note is! File || p.extension(note.path) != '.ytdl') continue;
    final part = File('${p.withoutExtension(note.path)}.part');
    if (!await part.exists()) continue;
    var counted = -1;
    try {
      final j = jsonDecode(await note.readAsString());
      counted = ((j as Map)['downloader'] as Map)['current_fragment']['index'] as int;
    } on Object {
      // a damaged note: starts again
    }
    final length = await part.length();
    final expected = counted * pieceBytes;
    if (counted >= 0 && (length == expected || (sizes.contains(length) && length < expected))) continue;
    if (counted > 0 && length > expected) {
      final file = await part.open(mode: FileMode.append);
      await file.truncate(expected);
      await file.close();
    } else {
      await part.delete();
      await note.delete();
    }
  }
}
