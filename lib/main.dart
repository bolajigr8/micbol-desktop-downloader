import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'features/downloads/downloads_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cache = await getApplicationCacheDirectory();
  runApp(
    ProviderScope(
      overrides: [workFolderProvider.overrideWithValue(Directory(p.join(cache.path, 'work')))],
      child: const DownloaderApp(),
    ),
  );
}
