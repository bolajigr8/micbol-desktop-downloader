import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';
import '../../core/download/download_choice.dart';
import '../../core/download/languages.dart';
import '../../core/download/media_info.dart';
import 'link_controller.dart';

/// The videos of a playlist, with ticks, and "1-5, 8" for long ones.
class ListItems extends StatefulWidget {
  const ListItems(this.state, this.controller, {super.key});

  final LinkState state;
  final LinkController controller;

  @override
  State<ListItems> createState() => _ListItemsState();
}

class _ListItemsState extends State<ListItems> {
  late final _text = TextEditingController(text: widget.state.items);

  @override
  void didUpdateWidget(ListItems old) {
    super.didUpdateWidget(old);
    // Ticks change the text; while typing it is already the same.
    if (widget.state.items != _text.text) _text.text = widget.state.items;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final entries = state.info!.entries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                onChanged: widget.controller.setItems,
                decoration: InputDecoration(
                  isDense: true,
                  border: const OutlineInputBorder(),
                  labelText: 'Which ones',
                  hintText: '1-5, 8, 10-',
                  errorText: itemsProblem(state.items),
                ),
              ),
            ),
            TextButton(onPressed: () => widget.controller.tickAll(true), child: const Text('All')),
            TextButton(onPressed: () => widget.controller.tickAll(false), child: const Text('None')),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: entries.length < 5 ? entries.length * 40 : 200,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ListView.builder(
              itemExtent: 40,
              itemCount: entries.length,
              itemBuilder: (context, i) => _item(context, i + 1, entries[i]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _item(BuildContext context, int number, EntryInfo e) {
    final on = widget.state.ticked.contains(number);
    return InkWell(
      onTap: e.unavailable ? null : () => widget.controller.tick(number, !on),
      child: Row(
        children: [
          Checkbox(value: on, onChanged: e.unavailable ? null : (v) => widget.controller.tick(number, v ?? false)),
          Expanded(
            child: Text(
              '$number.  ${e.title.isEmpty ? 'Video $number' : e.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(e.duration == null ? '' : clockOf(Duration(seconds: e.duration!.round()))),
          ),
        ],
      ),
    );
  }
}

/// Part of the video and subtitles: closed until wanted.
class MoreChoices extends StatelessWidget {
  const MoreChoices(this.state, this.controller, {super.key});

  final LinkState state;
  final LinkController controller;

  @override
  Widget build(BuildContext context) {
    final info = state.info!;
    final sound = state.option?.isAudio ?? false;
    final languages = _languages(info);
    final parts = !state.isList;
    final subtitles = !sound && languages.length > 1;
    if (!parts && !subtitles) return const SizedBox.shrink();
    final length = info.duration == null ? 'end' : clockOf(Duration(seconds: info.duration!.round()));
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        title: Text(
          parts && subtitles
              ? 'Only a part, subtitles'
              : parts
              ? 'Only a part'
              : 'Subtitles',
        ),
        // Closed, it still tells that subtitles are on (they can come from Settings).
        subtitle: subtitles && state.subtitles != null
            ? Text(
                'Subtitles: ${languages.where((l) => l.value == state.subtitles).firstOrNull?.label ?? state.subtitles}',
              )
            : null,
        childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (parts) ...[
            Row(
              children: [
                Expanded(child: _time('From', '0:00', controller.setFrom, state.from)),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: _time('To', length, controller.setTo, state.to)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                state.partProblem ?? 'Leave empty for the whole video. The cut can be a few seconds off.',
                style: TextStyle(
                  color: state.partProblem == null
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
          if (parts && subtitles) const SizedBox(height: AppSpacing.md),
          if (subtitles)
            DropdownMenu<String?>(
              label: const Text('Subtitles'),
              expandedInsets: EdgeInsets.zero,
              menuHeight: 280,
              enableFilter: true,
              requestFocusOnTap: true,
              initialSelection: state.subtitles,
              onSelected: controller.setSubtitles,
              dropdownMenuEntries: languages,
            ),
        ],
      ),
    );
  }

  Widget _time(String label, String hint, ValueChanged<String> onChanged, String value) => TextFormField(
    initialValue: value,
    onChanged: onChanged,
    decoration: InputDecoration(isDense: true, border: const OutlineInputBorder(), labelText: label, hintText: hint),
  );

  /// Written subtitles first; the site's automatic ones are marked, English first.
  List<DropdownMenuEntry<String?>> _languages(MediaInfo info) {
    final auto = info.autoSubtitles.entries.where((e) => !info.subtitles.containsKey(e.key)).toList()
      ..sort((a, b) {
        int rank(String code) => code.endsWith('-orig') ? 0 : (code == 'en' ? 1 : 2);
        final d = rank(a.key).compareTo(rank(b.key));
        return d != 0 ? d : a.value.compareTo(b.value);
      });
    return [
      const DropdownMenuEntry(value: null, label: 'No subtitles'),
      if (info.isList)
        for (final e in commonLanguages.entries) DropdownMenuEntry(value: e.key, label: e.value)
      else ...[
        for (final e in info.subtitles.entries) DropdownMenuEntry(value: e.key, label: e.value),
        for (final e in auto) DropdownMenuEntry(value: e.key, label: '${e.value} (automatic)'),
      ],
    ];
  }
}
