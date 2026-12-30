// Opens the real Windows app the way main() does, and takes pictures of Settings, History and About. No downloads.
// Run: flutter test integration_test/screens_test.dart -d windows --dart-define=OUT=C:/some/empty/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/download/wish.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:micbol_downloader/core/tools/ytdlp_update.dart';
import 'package:micbol_downloader/features/about/about_screen.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';
import 'package:micbol_downloader/features/history/history.dart';
import 'package:micbol_downloader/features/updates/updates.dart';

const out = String.fromEnvironment('OUT');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Settings and History in the real window', (tester) async {
    addOurLicenses(); // Flutter leaves its own list out in tests.
    final picture = GlobalKey();
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      final image = await (picture.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$out/$name.png').writeAsBytes(data!.buffer.asUint8List());
    }

    final real = File('$out/a saved video.mp4')..writeAsStringSync('x');
    final tools = ToolPaths.find();
    final updater = YtDlpUpdater(tools, Directory('$out/yt-dlp'));
    final store = HistoryStore(File('$out/history.json'));
    HistoryEntry entry(String title, String path) => HistoryEntry(
      link: readLink('https://youtu.be/abc')!,
      title: title,
      wish: const Wish(kind: SaveKind.video, size: 720),
      path: path,
      saved: DateTime.now(),
      bytes: 30 << 20,
    );
    store.save([entry('A saved video', real.path), entry('A video that was moved', '$out/gone.mp4')]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          toolsProvider.overrideWithValue(tools),
          updaterProvider.overrideWithValue(updater),
          workFolderProvider.overrideWithValue(Directory('$out/work')),
          historyStoreProvider.overrideWithValue(store),
        ],
        child: RepaintBoundary(key: picture, child: const DownloaderApp()),
      ),
    );
    await tester.pumpAndSettle();
    await shot('main');
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await shot('history');
    expect(find.text('The file was moved or deleted.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await shot('settings');
    await tester.scrollUntilVisible(find.text('Check now'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Check now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check now'));
    final app = ProviderScope.containerOf(picture.currentContext!);
    for (var i = 0; i < 600 && app.read(updatesProvider).message == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    debugPrint('CHECK ${app.read(updatesProvider).downloader} ${app.read(updatesProvider).message}');
    await shot('settings_end');
    await tester.ensureVisible(find.text('About this app'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About this app'));
    await tester.pumpAndSettle();
    // The icon is read from the disk.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await shot('about');
    await tester.scrollUntilVisible(find.text('All licences'), 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('All licences'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All licences'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await shot('licences');
    expect(find.text('FFmpeg'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(app.read(updatesProvider).message, 'The downloader is up to date.');
  });
}
