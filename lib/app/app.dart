import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/settings/settings.dart';
import 'router.dart';
import 'theme/app_theme.dart';

const String appName = 'MICBOL Downloader';

/// Root widget: light or dark as chosen in Settings (normally as Windows).
class DownloaderApp extends ConsumerWidget {
  const DownloaderApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: appName,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: ref.watch(settingsProvider.select((s) => s.look)),
    routerConfig: ref.watch(routerProvider),
  );
}
