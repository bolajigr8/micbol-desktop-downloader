// The real Windows app with real downloads (needs internet and tools/). Few links only: sites block many tries.
// Run: flutter test integration_test -d windows --dart-define=OUT=C:/some/empty/folder
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';
import 'package:micbol_downloader/features/downloads/job.dart';
import 'package:micbol_downloader/features/paste/link_controller.dart';

const out = String.fromEnvironment('OUT');
const link = String.fromEnvironment(
  'LINK',
  defaultValue: 'https://www.youtube.com/playlist?list=PLzH6n4zXuckquVnQ0KlMDxyT5YE-sA8Ps',
);
const items = String.fromEnvironment('ITEMS', defaultValue: '1-3');
const size = String.fromEnvironment('SIZE', defaultValue: '360p');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a playlist: pause, close and open again, continue, saved', (tester) async {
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

    Future<void> tapOn(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<ProviderContainer> open() async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            workFolderProvider.overrideWithValue(Directory('$out/work')),
            saveFolderProvider.overrideWith((ref) => Directory('$out/saved')),
          ],
          child: RepaintBoundary(key: picture, child: const DownloaderApp()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      return ProviderScope.containerOf(picture.currentContext!);
    }

    var app = await open();
    List<DownloadJob> jobs() => app.read(downloadsProvider);
    final clock = Stopwatch()..start();
    await tester.enterText(find.byType(TextField).first, link);
    await until(() => app.read(linkProvider).stage != Stage.reading);
    final read = app.read(linkProvider);
    debugPrint('LIST ${clock.elapsed} ${read.stage.name} ${read.failure?.name} ${read.info?.entries.length}');
    expect(read.stage, Stage.choosing);
    await tester.enterText(find.widgetWithText(TextField, 'Which ones'), items);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await shot('list');
    await tapOn(find.text(size));
    final count = app.read(linkProvider).ticked.length;
    await tapOn(find.text('Download $count videos'));
    clock.reset();
    await until(() => jobs().where((j) => (j.progress?.bytes ?? 0) > 300000).length >= 2, seconds: 120);
    await shot('two');

    // Like closing the window and starting again.
    final ids = [for (final j in jobs()) j.id];
    await app.read(downloadsProvider.notifier).stopForExit();
    app = await open();
    expect([for (final j in jobs()) j.id], ids);
    expect(jobs().every((j) => j.status == JobStatus.paused), isTrue);
    await shot('opened_again');
    await tapOn(find.text('Continue all ($count)'));
    await until(() => jobs().every((j) => !j.active), seconds: 280);
    await shot('saved');
    for (final j in jobs()) {
      debugPrint('JOB ${clock.elapsed} ${j.status.name} ${j.failure?.name} ${j.note} ${j.file?.path}');
    }
    expect(jobs().every((j) => j.status == JobStatus.done), isTrue);
  }, timeout: const Timeout(Duration(minutes: 9)));
}
