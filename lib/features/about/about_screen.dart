import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_spacing.dart';
import '../../core/tools/open_with_windows.dart';
import '../updates/updates.dart';

const String sourceCode = 'https://github.com/bolajigr8/micbol-desktop-downloader';

/// The programs that come with the app: name, licence, where its source code is.
const helperPrograms = [
  ('yt-dlp', 'Unlicense, with GPLv3+ parts', 'https://github.com/yt-dlp/yt-dlp'),
  ('FFmpeg', 'GPLv3', 'https://github.com/FFmpeg-Builds/FFmpeg-Builds/releases/tag/autobuild-2026-11-30-12-45'),
  ('Deno', 'MIT', 'https://github.com/denoland/deno/tree/v2.9.10'),
];

/// Adds the licences of the app and its programs to the list Flutter makes of its packages. From main.
void addOurLicenses() => LicenseRegistry.addLicense(() async* {
  for (final (name, file) in const [
    ('MICBOL Downloader', 'LICENSE'),
    ('yt-dlp', 'LICENSES/yt-dlp.txt'),
    ('yt-dlp', 'LICENSES/yt-dlp-third-party.txt'),
    ('FFmpeg', 'LICENSES/ffmpeg.txt'),
    ('Deno', 'LICENSES/deno.txt'),
  ]) {
    yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString(file, cache: false));
  }
});

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Image.asset('assets/icon.png', width: 64, height: 64, excludeFromSemantics: true),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('MICBOL Downloader', style: text.headlineSmall),
                            const Text('Version $appVersion'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Please download only what you may keep', style: text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    "Your own videos, videos that are free to share, or with the owner's permission. "
                    'Respect the rules of each site.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Private', style: text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'No account, no adverts, nothing is collected. The app only goes online for the links you paste and '
                    'to look for updates on GitHub.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Free software', style: text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  const Text('You may use, share and change this app under the GNU GPL, version 3.'),
                  const SizedBox(height: AppSpacing.sm),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        const _Source('MICBOL Downloader', 'GPLv3', sourceCode),
                        for (final (name, license, source) in helperPrograms) _Source(name, license, source),
                        ListTile(
                          title: const Text('All licences'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => showLicensePage(
                            context: context,
                            applicationName: 'MICBOL Downloader',
                            applicationVersion: appVersion,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source(this.name, this.license, this.source);

  final String name;
  final String license;
  final String source;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(name),
    subtitle: Text(license),
    trailing: TextButton(onPressed: () => openPage(source), child: const Text('Source code')),
  );
}
