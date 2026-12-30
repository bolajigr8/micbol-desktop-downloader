// Opens Windows' real "choose a folder" window from Settings. tool/choose_folder.ps1 answers it, so run them together:
//   powershell -ExecutionPolicy Bypass -File tool/choose_folder.ps1 "C:\some\folder"   (first, in the background)
//   flutter test integration_test/choose_folder_test.dart -d windows --dart-define=WANT=C:\some\folder
// Nothing is saved: the test has no settings file.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';
import 'package:micbol_downloader/features/history/history.dart';
import 'package:micbol_downloader/features/settings/settings.dart';

const want = String.fromEnvironment('WANT');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a folder chosen in the real Windows window becomes the save folder', (tester) async {
    final app = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          toolsProvider.overrideWithValue(ToolPaths.find()),
          workFolderProvider.overrideWithValue(Directory('$want/work')),
          historyStoreProvider.overrideWithValue(HistoryStore(File('$want/history.json'))),
        ],
        child: DownloaderApp(key: app),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change'));
    final box = ProviderScope.containerOf(app.currentContext!);
    for (var i = 0; i < 400 && box.read(settingsProvider).folder == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(box.read(settingsProvider).folder, want);
    await tester.pumpAndSettle();
    expect(find.text(want), findsOneWidget);
  });
}
