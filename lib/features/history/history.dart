import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/download/sites.dart';
import '../../core/download/wish.dart';

/// One saved download. Kept on this PC only.
class HistoryEntry {
  const HistoryEntry({
    required this.link,
    required this.title,
    required this.wish,
    required this.path,
    required this.saved,
    this.bytes,
    this.folder,
    this.number,
  });

  final FoundLink link;
  final String title;
  final Wish wish;
  final String path;
  final DateTime saved;
  final int? bytes;

  /// The playlist's folder and number, for "Download again".
  final String? folder;
  final String? number;

  Map<String, Object?> toJson() => {
    'url': link.url,
    'title': title,
    'wish': wish.toJson(),
    'path': path,
    'saved': saved.toIso8601String(),
    'bytes': bytes,
    'folder': folder,
    'number': number,
  };

  static HistoryEntry? fromJson(Map<String, Object?> j) {
    final link = readLink('${j['url']}');
    if (link == null) return null;
    return HistoryEntry(
      link: link,
      title: '${j['title']}',
      wish: Wish.fromJson((j['wish']! as Map).cast()),
      path: '${j['path']}',
      saved: DateTime.parse('${j['saved']}'),
      bytes: j['bytes'] as int?,
      folder: j['folder'] as String?,
      number: j['number'] as String?,
    );
  }
}

class HistoryStore {
  const HistoryStore(this.file);

  final File file;

  List<HistoryEntry> load() {
    try {
      if (!file.existsSync()) return const [];
      return [
        for (final j in jsonDecode(file.readAsStringSync()) as List)
          if (HistoryEntry.fromJson((j as Map).cast()) case final HistoryEntry e) e,
      ];
    } on Object {
      return const []; // a damaged history must never stop the app
    }
  }

  void save(List<HistoryEntry> entries) {
    try {
      if (entries.isEmpty) {
        if (file.existsSync()) file.deleteSync();
        return;
      }
      file.parent.createSync(recursive: true);
      File('${file.path}.new')
        ..writeAsStringSync(jsonEncode([for (final e in entries) e.toJson()]), flush: true)
        ..renameSync(file.path);
    } on FileSystemException {
      // Disk full or in use: the saved video itself is fine.
    }
  }
}

/// Set in main.
final historyStoreProvider = Provider<HistoryStore?>((ref) => null);

final historyProvider = NotifierProvider<HistoryController, List<HistoryEntry>>(HistoryController.new);

/// Newest first.
class HistoryController extends Notifier<List<HistoryEntry>> {
  static const int most = 1000;

  @override
  List<HistoryEntry> build() => ref.watch(historyStoreProvider)?.load() ?? const [];

  void _keep(List<HistoryEntry> entries) {
    state = entries;
    ref.read(historyStoreProvider)?.save(entries);
  }

  void add(HistoryEntry entry) => _keep([entry, ...state.take(most - 1)]);

  /// Only the row; the file stays.
  void remove(HistoryEntry entry) => _keep([
    for (final e in state)
      if (!identical(e, entry)) e,
  ]);

  void clear() => _keep(const []);
}
