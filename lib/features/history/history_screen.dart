import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_spacing.dart';
import '../../core/download/media_info.dart';
import '../../core/tools/open_with_windows.dart';
import '../downloads/downloads_controller.dart';
import '../settings/save_folder.dart';
import '../settings/settings.dart';
import 'history.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _search = '';

  Future<void> _clear() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear the history?'),
        content: const Text('Only this list is emptied. Your saved videos and sounds stay where they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
        ],
      ),
    );
    if (sure == true) ref.read(historyProvider.notifier).clear();
  }

  Future<void> _again(HistoryEntry e) async {
    final saveIn = await askSaveFolder(ref);
    if (saveIn == null || !mounted) return;
    ref.read(downloadsProvider.notifier).add([
      NewJob(link: e.link, title: e.title, wish: e.wish, saveIn: saveIn, folder: e.folder, number: e.number),
    ]);
    context.pop(); // to the download list
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(historyProvider);
    final keeps = ref.watch(settingsProvider.select((s) => s.keepHistory));
    final words = _search.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final found = [
      for (final e in all)
        if (words.every('${e.title} ${e.link.site.name} ${e.folder ?? ''}'.toLowerCase().contains)) e,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (all.isNotEmpty) TextButton(onPressed: _clear, child: const Text('Clear all')),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 768),
          child: all.isEmpty
              ? Center(
                  child: Text(
                    keeps ? 'What you save will be listed here.' : 'The history is switched off in Settings.',
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
                      child: TextField(
                        onChanged: (text) => setState(() => _search = text),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.search_rounded),
                          hintText: 'Search',
                        ),
                      ),
                    ),
                    Expanded(
                      child: found.isEmpty
                          ? const Center(child: Text('Nothing found.'))
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
                              itemCount: found.length,
                              itemBuilder: (_, i) => _Row(found[i], () => _again(found[i]), key: ObjectKey(found[i])),
                            ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Row extends ConsumerStatefulWidget {
  const _Row(this.entry, this.again, {super.key});

  final HistoryEntry entry;
  final VoidCallback again;

  @override
  ConsumerState<_Row> createState() => _RowState();
}

class _RowState extends ConsumerState<_Row> {
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  /// Not on the screen's own time: a sleeping or unplugged drive can take seconds to answer.
  Future<void> _look() async {
    final there = await File(widget.entry.path).exists();
    if (mounted && there == _gone) setState(() => _gone = !there);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final file = File(e.path);
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${e.number == null ? '' : '${e.number}  '}${e.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      dayText(e.saved, DateTime.now()),
                      e.link.site.name,
                      e.wish.summary,
                      if (e.bytes != null) sizeLabel(e.bytes!),
                    ].join('  ·  '),
                    style: muted,
                  ),
                  if (_gone) Text('The file was moved or deleted.', style: muted),
                ],
              ),
            ),
            if (!_gone) ...[
              IconButton(tooltip: 'Play', onPressed: () => playFile(file), icon: const Icon(Icons.play_arrow_rounded)),
              IconButton(
                tooltip: 'Open folder',
                onPressed: () => openFolder(file),
                icon: const Icon(Icons.folder_open_rounded),
              ),
            ],
            IconButton(tooltip: 'Download again', onPressed: widget.again, icon: const Icon(Icons.download_rounded)),
            IconButton(
              tooltip: 'Remove from this list',
              onPressed: () => ref.read(historyProvider.notifier).remove(e),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Today 14:05", "Yesterday 09:30", "28 Dec 2026".
String dayText(DateTime day, DateTime now) {
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  final time = '${'${day.hour}'.padLeft(2, '0')}:${'${day.minute}'.padLeft(2, '0')}';
  if (days == 0) return 'Today $time';
  if (days == 1) return 'Yesterday $time';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${day.day} ${months[day.month - 1]} ${day.year}';
}
