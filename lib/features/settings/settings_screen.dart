import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme/app_spacing.dart';
import '../../core/download/languages.dart';
import '../downloads/downloads_controller.dart';
import '../updates/updates.dart';
import 'save_folder.dart';
import 'settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final change = ref.read(settingsProvider.notifier).change;
    final folder = ref.watch(saveFolderProvider).value?.path;
    final updates = ref.watch(updatesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Group('Saving', [
                    ListTile(
                      title: const Text('Save folder'),
                      subtitle: Text(folder ?? ''),
                      trailing: Wrap(
                        children: [
                          if (settings.folder != null)
                            TextButton(
                              onPressed: () => change((s) => s.copyWith(folder: () => null)),
                              child: const Text('Use the normal one'),
                            ),
                          TextButton(
                            onPressed: () async {
                              final chosen = await ref.read(chooseFolderProvider)(folder);
                              if (chosen != null) change((s) => s.copyWith(folder: () => chosen));
                            },
                            child: const Text('Change'),
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Ask where to save each time'),
                      subtitle: const Text('It starts at the folder you chose last.'),
                      value: settings.askFolder,
                      onChanged: (v) => change((s) => s.copyWith(askFolder: v)),
                    ),
                    _Pick<int>('Downloads at the same time', settings.atOnce, const {
                      1: '1',
                      2: '2',
                      3: '3',
                    }, (v) => change((s) => s.copyWith(atOnce: v))),
                  ]),
                  _Group('Your usual choice', [
                    _Pick<UsualChoice>(
                      'Size or sound',
                      settings.usual,
                      {for (final u in UsualChoice.values) u: u.label},
                      (v) => change((s) => s.copyWith(usual: v)),
                      note: 'A video without this size takes the next smaller one.',
                    ),
                    _Pick<bool>(
                      'Kind of file',
                      settings.playsEverywhere,
                      const {false: 'Fast', true: 'Plays everywhere'},
                      (v) => change((s) => s.copyWith(playsEverywhere: v)),
                      note: 'Fast files are smaller. Some older phones, TVs and players can\'t open them.',
                    ),
                    _Pick<String?>(
                      'Subtitles',
                      settings.subtitles,
                      const {null: 'None', ...commonLanguages},
                      (v) => change((s) => s.copyWith(subtitles: () => v)),
                      note: 'When the video has them.',
                    ),
                  ]),
                  _Group('App', [
                    _Pick<ThemeMode>('Look', settings.look, const {
                      ThemeMode.system: 'Same as Windows',
                      ThemeMode.light: 'Light',
                      ThemeMode.dark: 'Dark',
                    }, (v) => change((s) => s.copyWith(look: v))),
                    SwitchListTile(
                      title: const Text('Keep a history'),
                      subtitle: const Text('Only on this computer.'),
                      value: settings.keepHistory,
                      onChanged: (v) => change((s) => s.copyWith(keepHistory: v)),
                    ),
                    SwitchListTile(
                      title: const Text('Update by itself'),
                      subtitle: const Text(
                        'Sites change often, so the downloader inside the app needs updates (about 24 MB each).',
                      ),
                      value: settings.updates,
                      onChanged: (v) => change((s) => s.copyWith(updates: v)),
                    ),
                    ListTile(
                      title: const Text('App $appVersion'),
                      subtitle: Text(
                        [
                          if (updates.downloader != null) 'Downloader: yt-dlp ${updates.downloader}',
                          if (updates.checking) 'Looking for updates…' else ?updates.message,
                          if (updates.newApp != null) 'Version ${updates.newApp} of the app is ready.',
                        ].join('\n'),
                      ),
                      trailing: TextButton(
                        onPressed: updates.checking ? null : ref.read(updatesProvider.notifier).checkNow,
                        child: const Text('Check now'),
                      ),
                    ),
                    ListTile(
                      title: const Text('About this app'),
                      subtitle: const Text('Licences, source code and privacy.'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.about),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        Card(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          child: Column(children: children),
        ),
      ],
    ),
  );
}

class _Pick<T> extends StatelessWidget {
  const _Pick(this.title, this.value, this.choices, this.onPicked, {this.note});

  final String title;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> onPicked;
  final String? note;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: note == null ? null : Text(note!),
    trailing: DropdownButton<T>(
      value: value,
      underline: const SizedBox.shrink(),
      items: [
        for (final c in choices.entries)
          DropdownMenuItem(value: c.key, alignment: AlignmentDirectional.centerEnd, child: Text(c.value)),
      ],
      // null is a real choice here ("None").
      onChanged: (v) => onPicked(v as T),
    ),
  );
}
