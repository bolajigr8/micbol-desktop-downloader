import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app.dart';
import '../../app/router.dart';
import '../../app/theme/app_spacing.dart';
import '../../core/download/download_choice.dart';
import '../../core/download/media_info.dart';
import '../../core/download/save_options.dart';
import '../../core/download/sites.dart';
import '../../core/tools/github_release.dart';
import '../../core/tools/open_with_windows.dart';
import '../downloads/downloads_controller.dart';
import '../downloads/downloads_list.dart';
import '../downloads/words.dart';
import '../settings/save_folder.dart';
import '../updates/updates.dart';
import 'link_controller.dart';
import 'more_choices.dart';

/// Paste a link → choose → it joins the download list below.
class PasteScreen extends ConsumerStatefulWidget {
  const PasteScreen({super.key});

  @override
  ConsumerState<PasteScreen> createState() => _PasteScreenState();
}

class _PasteScreenState extends ConsumerState<PasteScreen> {
  final _text = TextEditingController();
  late final LinkController _controller = ref.read(linkProvider.notifier);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    final downloads = ref.read(downloadsProvider.notifier);
    final link = _controller;
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await Future.wait([downloads.stopForExit(), link.stopForExit()]);
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Ctrl+V anywhere in the window, whatever was clicked last. A text box that is being typed in handles its own.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyV ||
        !HardwareKeyboard.instance.isControlPressed ||
        !(ModalRoute.isCurrentOf(context) ?? true)) {
      return false;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<EditableText>() != null) return false;
    unawaited(_paste());
    return true;
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted || text.isEmpty) return;
    _text.text = text;
    _controller.setText(text);
  }

  Future<void> _download() async {
    final state = ref.read(linkProvider);
    final count = state.ticked.length;
    if (state.isList && count > 50) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Download $count videos?'),
          content: const Text('This can take a long time and a lot of space. The site may also ask for breaks.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes, download')),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    final folder = await askSaveFolder(ref);
    if (folder == null || !mounted) return;
    _controller.download(saveIn: folder);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(linkProvider);
    final ids = ref.watch(downloadsProvider.select((jobs) => jobs.map((j) => j.id).join(' ')));
    final jobs = ids.isEmpty ? const <String>[] : ids.split(' ');
    final welcome = state.stage == Stage.empty && jobs.isEmpty;
    Widget centred(Widget child) => Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
    );
    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _NewVersion(),
        if (welcome) const _Welcome(),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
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
                onPressed: _paste,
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
          Stage.choosing => [_VideoCard(state.info!), _Choices(state, _controller, _download)],
          Stage.failed => [_Failed(state, _controller)],
        },
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text(appName),
        actions: [
          IconButton(
            tooltip: 'History',
            onPressed: () => context.push(AppRoutes.history),
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push(AppRoutes.settings),
            icon: const Icon(Icons.settings_rounded),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: welcome
          ? Center(
              child: SingleChildScrollView(padding: const EdgeInsets.all(AppSpacing.lg), child: centred(top)),
            )
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg),
                  sliver: SliverToBoxAdapter(child: centred(top)),
                ),
                if (jobs.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                    sliver: SliverToBoxAdapter(
                      child: centred(const Align(alignment: Alignment.centerLeft, child: DownloadsHeader())),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
                    sliver: SliverList.builder(
                      itemCount: jobs.length,
                      itemBuilder: (_, i) => centred(JobTile(jobs[i], key: ValueKey(jobs[i]))),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// A quiet line when a newer app is ready.
class _NewVersion extends ConsumerWidget {
  const _NewVersion();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(updatesProvider.select((u) => u.newApp));
    if (version == null) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        leading: const Icon(Icons.new_releases_rounded),
        title: Text('Version $version is ready'),
        trailing: Wrap(
          children: [
            TextButton(onPressed: () => openPage('$appReleases/latest'), child: const Text('Get it')),
            IconButton(
              tooltip: 'Not now',
              onPressed: ref.read(updatesProvider.notifier).hideNewApp,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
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
    final length = info.isList
        ? '${info.entries.length} videos'
        : info.duration == null
        ? ''
        : clockOf(Duration(seconds: info.duration!.round()));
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
  const _Choices(this.state, this.controller, this.onDownload);

  final LinkState state;
  final LinkController controller;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final reasons = state.reasons.map(reasonText).nonNulls;
    final option = state.option;
    final count = state.ticked.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.link!.kind == LinkKind.videoInList) ...[
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.movie_rounded), label: Text('This video')),
              ButtonSegment(value: true, icon: Icon(Icons.playlist_play_rounded), label: Text('Whole list')),
            ],
            selected: {state.isList},
            onSelectionChanged: (s) => controller.setWholeList(s.first),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (state.isList) ...[ListItems(state, controller), const SizedBox(height: AppSpacing.sm)],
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
        if (state.isList)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              'A video without this size takes the next smaller one. Sizes in MB show when each video starts.',
              textAlign: TextAlign.center,
              style: muted,
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        MoreChoices(state, controller),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: state.canDownload ? onDownload : null,
          icon: const Icon(Icons.download_rounded),
          label: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(
              state.isList
                  ? 'Download $count ${count == 1 ? 'video' : 'videos'}'
                  : option == null
                  ? 'Download'
                  : 'Download ${option.label}',
            ),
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

class _Failed extends StatelessWidget {
  const _Failed(this.state, this.controller);

  final LinkState state;
  final LinkController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(Icons.info_outline_rounded, size: 48, color: Theme.of(context).colorScheme.error),
      const SizedBox(height: AppSpacing.sm),
      Text(failureText(state.failure!), textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.md),
      FilledButton(onPressed: controller.retry, child: const Text('Try again')),
    ],
  );
}
