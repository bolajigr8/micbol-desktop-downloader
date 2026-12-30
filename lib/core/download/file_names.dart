/// Safe Windows file names, and never overwriting a file (CLAUDE.md rule 3).
library;

import 'dart:io';

import 'package:path/path.dart' as p;

final RegExp _reserved = RegExp(r'^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\..*)?$', caseSensitive: false);

/// Removes what can't be in a Windows file name and trims it to a sensible length.
String cleanFileName(String name) {
  var s = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  // By whole characters, so an emoji is never cut in half.
  if (s.runes.length > 80) s = String.fromCharCodes(s.runes.take(80)).trim();
  s = s.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (s.isEmpty) return 'Video';
  return _reserved.hasMatch(s) ? '_$s' : s;
}

/// Moves [from] into [folder] as [title]; adds " (2)", " (3)" … when the name is taken.
/// [start] ("01 ") and [end] (" (1.00-2.30)") are never cut off. Returns the new file.
Future<File> moveWithoutOverwriting(
  File from,
  Directory folder,
  String title, {
  String start = '',
  String end = '',
}) async {
  await folder.create(recursive: true);
  final name = '$start${cleanFileName(title)}$end';
  final ext = p.extension(from.path);
  for (var i = 1; ; i++) {
    final to = File(p.join(folder.path, '$name${i == 1 ? '' : ' ($i)'}$ext'));
    if (await FileSystemEntity.type(to.path) != FileSystemEntityType.notFound) continue;
    // Take the name first (fails if another program was faster); renaming alone would replace the other file.
    try {
      await to.create(exclusive: true);
    } on FileSystemException {
      if (i < 1000 && await to.exists()) continue;
      rethrow;
    }
    try {
      try {
        await from.rename(to.path);
      } on FileSystemException {
        await from.copy(to.path); // another drive
      }
      return to;
    } on Object {
      await to.delete(); // the empty file made above
      rethrow;
    }
  }
}
