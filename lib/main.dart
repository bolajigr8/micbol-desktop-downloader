import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/tools/tools_runner.dart';
import 'core/tools/ytdlp_update.dart';
import 'features/about/about_screen.dart';
import 'features/downloads/downloads_controller.dart';
import 'features/history/history.dart';
import 'features/settings/settings.dart';
import 'features/updates/updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  addOurLicenses();
  final (cache, own, prefs) = await (
    getApplicationCacheDirectory(),
    getApplicationSupportDirectory(),
    _settings(),
  ).wait;
  final tools = ToolPaths.find();
  final updater = YtDlpUpdater(tools, Directory(p.join(cache.path, 'yt-dlp')));
  await updater.prepare();
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      toolsProvider.overrideWithValue(tools),
      updaterProvider.overrideWithValue(updater),
      workFolderProvider.overrideWithValue(Directory(p.join(cache.path, 'work'))),
      historyStoreProvider.overrideWithValue(HistoryStore(File(p.join(own.path, 'history.json')))),
    ],
  );
  runApp(UncontrolledProviderScope(container: container, child: const DownloaderApp()));
  container.read(updatesProvider.notifier).start();
}

/// Null when the settings file is damaged: the app must still open.
Future<SharedPreferences?> _settings() async {
  try {
    return await SharedPreferences.getInstance();
  } on Object {
    return null;
  }
}
