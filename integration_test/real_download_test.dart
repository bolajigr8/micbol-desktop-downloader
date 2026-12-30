// The real Windows app with a real download (needs internet and tools/). One link only: sites block many tries.
// Run: flutter test integration_test -d windows --dart-define=OUT=C:/some/empty/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/features/paste/download_controller.dart';

const out = String.fromEnvironment('OUT');
const link = String.fromEnvironment('LINK', defaultValue: 'https://www.youtube.com/watch?v=aqz-KE-bpKQ');
const size = String.fromEnvironment('SIZE', defaultValue: '360p');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('paste, cancel once, then save', (tester) async {
    final picture = GlobalKey();
    Future<void> shot(String name) async {
      final box = picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$out/$name.png').writeAsBytes(data!.buffer.asUint8List());
    }

    Future<void> until(bool Function() ready, {int seconds = 90}) async {
      final clock = Stopwatch()..start();
      while (!ready()) {
        if (clock.elapsed.inSeconds > seconds) fail('waited too long');
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> tapText(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(text));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [saveFolderProvider.overrideWith((ref) => Directory('$out/saved'))],
        child: RepaintBoundary(key: picture, child: const DownloaderApp()),
      ),
    );
    final container = ProviderScope.containerOf(picture.currentContext!);
    DownloadState now() => container.read(downloadProvider);
    await tester.pump(const Duration(seconds: 1));

    final clock = Stopwatch()..start();
    await tester.enterText(find.byType(TextField), link);
    await until(() => now().stage != Stage.reading);
    debugPrint('READ ${clock.elapsed} ${now().stage.name} ${now().failure?.name}');
    expect(now().stage, Stage.choosing);
    await tester.pump(const Duration(seconds: 2));
    await shot('choices');
    for (final o in now().options) {
      debugPrint('OPTION ${o.label} ${o.formats} ${o.fileBytes}');
    }

    // The biggest file, stopped on the way.
    await tapText('Download ${now().selected}');
    await until(() => (now().progress?.bytes ?? 0) > 1000000);
    await shot('progress');
    await tapText('Cancel');
    await until(() => now().stage == Stage.choosing, seconds: 15);

    final wanted = now().options.firstWhere((o) => o.label == size, orElse: () => now().options.first).label;
    if (now().selected != wanted) await tapText(wanted);
    clock.reset();
    await tapText('Download $wanted');
    await until(() => now().stage != Stage.downloading, seconds: 120);
    debugPrint('SAVED ${clock.elapsed} ${now().stage.name} ${now().failure?.name} ${now().file?.path}');
    await shot('done');
    expect(now().stage, Stage.done);
    expect(await now().file!.length(), greaterThan(1000000));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
