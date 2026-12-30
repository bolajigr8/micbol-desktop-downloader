import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app.dart';
import '../../app/theme/app_spacing.dart';
import '../../core/download/download_choice.dart';
import '../../core/download/media_info.dart';
import '../../core/download/save_options.dart';
import 'download_controller.dart';
import 'words.dart';

/// Paste a link → choose → save.
class PasteScreen extends ConsumerStatefulWidget {
  const PasteScreen({super.key});

  @override
  ConsumerState<PasteScreen> createState() => _PasteScreenState();
}

class _PasteScreenState extends ConsumerState<PasteScreen> {
  final _text = TextEditingController();
  late final DownloadController _controller = ref.read(downloadProvider.notifier);
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onExitRequested: () async {
      await _controller.stopForExit();
      return AppExitResponse.exit;
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted || text.isEmpty || _controller.busy) return;
    _text.text = text;
    _controller.setText(text);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(downloadProvider);
    final busy = state.stage == Stage.downloading;
    // Ctrl+V anywhere in the window (the text box handles its own).
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.keyV, control: true): _paste},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(title: const Text(appName)),
          body: Align(
            alignment: state.stage == Stage.empty ? Alignment.center : Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (state.stage == Stage.empty) const _Welcome(),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _text,
                            enabled: !busy,
                            onChanged: _controller.setText,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.link_rounded),
                              hintText: 'https://…',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        SizedBox(
                          height: 56,
                          child: FilledButton.icon(
                            onPressed: busy ? null : _paste,
                            icon: const Icon(Icons.content_paste_rounded),
                            label: const Text('Paste'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ...switch (state.stage) {
                      Stage.empty => const <Widget>[],
                      Stage.reading => [_Reading(site: state.link!.site.name)],
                      Stage.choosing => [_VideoCard(state.info!), _Choices(state, _controller)],
                      Stage.downloading => [_VideoCard(state.info!), _Progress(state, _controller)],
                      Stage.done => [_VideoCard(state.info!), _Done(state, _controller)],
                      Stage.failed => [if (state.info != null) _VideoCard(state.info!), _Failed(state, _controller)],
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        children: [
          Icon(Icons.download_rounded, size: 64, color: theme.colorScheme.primary),
          const SizedBox(height: AppSpacing.md),
          Text('Paste a link', style: theme.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Save a video or its sound to this computer.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading({required this.site});

  final String site;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      children: [
        const LinearProgressIndicator(),
        const SizedBox(height: AppSpacing.md),
        Text('Looking at the link ($site)…'),
      ],
    ),
  );
}

class _VideoCard extends StatelessWidget {
  const _VideoCard(this.info);

  final MediaInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final length = info.duration == null ? '' : clockOf(Duration(seconds: info.duration!.round()));
    final details = [info.uploader ?? '', length].where((t) => t.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.sm),
            child: SizedBox(
              width: 144,
              height: 81,
              child: info.thumbnail == null
                  ? const _NoPicture()
                  : Image.network(
                      info.thumbnail!,
                      fit: BoxFit.cover,
                      cacheWidth: 288,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const _NoPicture(),
                    ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(info.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                if (details.isNotEmpty)
                  Text(details, style: TextStyle(color: theme.colorScheme.onSurfaceVariant), maxLines: 1),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoPicture extends StatelessWidget {
  const _NoPicture();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    child: const Center(child: Icon(Icons.movie_rounded)),
  );
}

class _Choices extends StatelessWidget {
  const _Choices(this.state, this.controller);

  final DownloadState state;
  final DownloadController controller;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final reasons = state.reasons.map(reasonText).nonNulls;
    final option = state.option;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, icon: Icon(Icons.bolt_rounded), label: Text('Fast')),
            ButtonSegment(value: true, icon: Icon(Icons.devices_rounded), label: Text('Plays everywhere')),
          ],
          selected: {state.playsEverywhere},
          onSelectionChanged: (s) => controller.setPlaysEverywhere(s.first),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          state.playsEverywhere
              ? 'Plays on almost every phone, TV and computer. Bigger files, so it takes longer.'
              : 'The smallest file for each picture size. Some older phones, TVs and players can\'t open it.',
          textAlign: TextAlign.center,
          style: muted,
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [for (final o in state.options) _tile(context, o)]),
        ),
        for (final reason in reasons)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(reason, textAlign: TextAlign.center, style: muted),
          ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: option == null ? null : controller.download,
          icon: const Icon(Icons.download_rounded),
          label: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(option == null ? 'Download' : 'Download ${option.label}'),
          ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, SaveOption o) {
    final colors = Theme.of(context).colorScheme;
    final selected = o.label == state.selected;
    return ListTile(
      dense: true,
      selected: selected,
      selectedColor: colors.onSurface,
      selectedTileColor: colors.primaryContainer,
      leading: Icon(
        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        color: selected ? colors.primary : null,
      ),
      title: Text(o.label == state.recommended ? '${o.label}  ·  Recommended' : o.label),
      trailing: Text(o.fileBytes == null ? '' : sizeLabel(o.fileBytes!)),
      onTap: () => controller.select(o),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.state, this.controller);

  final DownloadState state;
  final DownloadController controller;

  @override
  Widget build(BuildContext context) {
    final now = state.progress;
    final percent = now?.fraction == null ? '' : '  ${(now!.fraction! * 100).floor()}%';
    final details = now == null || now.finishing
        ? ''
        : [
            now.totalBytes == null ? sizeLabel(now.bytes) : '${sizeLabel(now.bytes)} of ${sizeLabel(now.totalBytes!)}',
            if (now.speed != null) '${sizeLabel(now.speed!.round())} a second',
            if (now.left != null) leftText(now.left!),
          ].join('  ·  ');
    final title = now == null
        ? 'Starting…'
        : now.finishing
        ? 'Almost done: getting the file ready…'
        : 'Saving ${state.selected}$percent';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        LinearProgressIndicator(value: now?.fraction, minHeight: 8, borderRadius: BorderRadius.circular(4)),
        const SizedBox(height: AppSpacing.sm),
        Text(details),
        const SizedBox(height: AppSpacing.md),
        Align(
          child: OutlinedButton.icon(
            onPressed: controller.stop,
            icon: const Icon(Icons.close_rounded),
            label: const Text('Cancel'),
          ),
        ),
      ],
    );
  }
}

class _Done extends StatelessWidget {
  const _Done(this.state, this.controller);

  final DownloadState state;
  final DownloadController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(Icons.check_circle_rounded, size: 48, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: AppSpacing.sm),
      Text('Saved', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: AppSpacing.xs),
      SelectableText(state.file!.path, textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.md),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          FilledButton.icon(
            onPressed: controller.play,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Play'),
          ),
          OutlinedButton.icon(
            onPressed: controller.openFolder,
            icon: const Icon(Icons.folder_open_rounded),
            label: const Text('Open folder'),
          ),
          TextButton(onPressed: controller.chooseAgain, child: const Text('Save another size')),
        ],
      ),
    ],
  );
}

class _Failed extends StatelessWidget {
  const _Failed(this.state, this.controller);

  final DownloadState state;
  final DownloadController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(Icons.info_outline_rounded, size: 48, color: Theme.of(context).colorScheme.error),
      const SizedBox(height: AppSpacing.sm),
      Text(
        state.isListLink
            ? 'This link is a whole list or channel. For now, paste the link of one video.'
            : failureText(state.failure!),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: AppSpacing.md),
      if (!state.isListLink)
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            FilledButton(onPressed: controller.retry, child: const Text('Try again')),
            if (state.info != null)
              TextButton(onPressed: controller.chooseAgain, child: const Text('Pick another choice')),
          ],
        ),
    ],
  );
}
