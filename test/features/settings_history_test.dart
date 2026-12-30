import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/download/wish.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:micbol_downloader/core/tools/ytdlp_update.dart';
import 'package:micbol_downloader/features/about/about_screen.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';
import 'package:micbol_downloader/features/downloads/job.dart';
import 'package:micbol_downloader/features/history/history.dart';
import 'package:micbol_downloader/features/history/history_screen.dart';
import 'package:micbol_downloader/features/settings/settings.dart';
import 'package:micbol_downloader/features/settings/settings_screen.dart';
import 'package:micbol_downloader/features/updates/updates.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_engine.dart';
import 'paste_screen_test.dart' show NoStore, info, link;

class FakeUpdater extends YtDlpUpdater {
  FakeUpdater(this.result) : super(ToolPaths('none'), Directory('none'));

  UpdateResult result;
  int asked = 0;
  void Function()? onUpdate;

  @override
  Future<UpdateResult> update() async {
    asked++;
    onUpdate?.call();
    return result;
  }

  @override
  Future<String?> currentVersion() async => '2026.12.12';
}

HistoryEntry entry(String title, {String path = r'Q:\none\a.mp4'}) => HistoryEntry(
  link: readLink('https://youtu.be/$title')!,
  title: title,
  wish: const Wish(kind: SaveKind.video, size: 720),
  path: path,
  saved: DateTime.now(),
  bytes: 1048576,
);

void main() {
  late FakeEngine engine;
  late FakeUpdater updater;
  late SharedPreferences prefs;
  String? newestApp;

  Future<void> prepare([Map<String, Object> saved = const {}]) async {
    SharedPreferences.setMockInitialValues(saved);
    prefs = await SharedPreferences.getInstance();
    engine = FakeEngine((_, {required wholeList}) => info);
    updater = FakeUpdater(UpdateResult.alreadyNewest);
    newestApp = null;
  }

  ProviderContainer container({HistoryStore? history}) => ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      engineProvider.overrideWithValue(engine),
      updaterProvider.overrideWithValue(updater),
      latestAppProvider.overrideWithValue(() async => newestApp),
      jobStoreProvider.overrideWithValue(NoStore()),
      historyStoreProvider.overrideWithValue(history),
      chooseFolderProvider.overrideWithValue((_) async => r'D:\My videos'),
      saveFolderProvider.overrideWith(
        (ref) => Directory(ref.watch(settingsProvider.select((s) => s.folder)) ?? r'C:\Saved'),
      ),
    ],
  );

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));
  NewJob job(String name) => NewJob(
    link: readLink('https://youtu.be/$name')!,
    title: name,
    wish: const Wish(kind: SaveKind.video),
  );

  test('the version in the app is the one in pubspec.yaml', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: $appVersion+'));
  });

  testWidgets('About: from Settings; version, every program with its licence, all licences', (tester) async {
    addOurLicenses();
    await tester.runAsync(prepare);
    final app = container();
    addTearDown(app.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: app, child: const DownloaderApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('About this app'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('About this app'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About this app'));
    await tester.pumpAndSettle();
    expect(find.text('Version $appVersion'), findsOneWidget);
    for (final (name, license, _) in helperPrograms) {
      expect(find.text(name), findsOneWidget);
      expect(find.text(license), findsWidgets);
    }
    final names = (await tester.runAsync(() => LicenseRegistry.licenses.expand((l) => l.packages).toSet()))!;
    expect(names, containsAll(['MICBOL Downloader', 'yt-dlp', 'FFmpeg', 'Deno']));
  });

  test('settings are kept; strange ones become the normal ones', () async {
    await prepare();
    final app = container();
    app
        .read(settingsProvider.notifier)
        .change(
          (s) => s.copyWith(
            folder: () => r'D:\x',
            usual: UsualChoice.mp3,
            atOnce: 3,
            look: ThemeMode.dark,
            updates: false,
          ),
        );
    app.dispose();
    final again = container();
    addTearDown(again.dispose);
    final s = again.read(settingsProvider);
    expect((s.folder, s.usual, s.atOnce, s.look, s.updates), (r'D:\x', UsualChoice.mp3, 3, ThemeMode.dark, false));
    final odd = AppSettings.fromJson({'atOnce': 99, 'usual': 'zz', 'folder': 5});
    expect((odd.atOnce, odd.usual, odd.folder, odd.updates), (3, UsualChoice.recommended, null, true));
    await prepare({'settings': '{'});
    final broken = container();
    addTearDown(broken.dispose);
    expect(broken.read(settingsProvider).atOnce, 2);
  });

  test('three at once: the third starts as soon as it is chosen', () async {
    await prepare();
    final app = container();
    addTearDown(app.dispose);
    app.read(downloadsProvider.notifier).add([job('a'), job('b'), job('c')]);
    await settle();
    expect(engine.saves, hasLength(2));
    app.read(settingsProvider.notifier).change((s) => s.copyWith(atOnce: 3));
    await settle();
    expect(engine.saves, hasLength(3));
  });

  test('the site changed: updates yt-dlp and tries once more, only once', () async {
    await prepare();
    updater
      ..result = UpdateResult.updated
      ..onUpdate = () => engine.readFails = null;
    engine.readFails = FailureKind.outdated;
    final app = container();
    addTearDown(app.dispose);
    app.read(downloadsProvider.notifier).add([job('a')]);
    await settle();
    expect(updater.asked, 1);
    expect(app.read(downloadsProvider).single.status, JobStatus.running);
    engine.saves.single.fail(FailureKind.outdated);
    await settle();
    expect(updater.asked, 1);
    expect(app.read(downloadsProvider).single.failure, FailureKind.outdated);
  });

  test('updates switched off: never asks', () async {
    await prepare({'settings': jsonEncode(const AppSettings(updates: false).toJson())});
    engine.readFails = FailureKind.outdated;
    final app = container();
    addTearDown(app.dispose);
    app.read(updatesProvider.notifier).start();
    app.read(downloadsProvider.notifier).add([job('a')]);
    await settle();
    expect(updater.asked, 0);
    expect(app.read(downloadsProvider).single.status, JobStatus.failed);
  });

  test('looks once a day, and tells about a newer app', () async {
    await prepare();
    newestApp = '9.0.0';
    final app = container();
    app.read(updatesProvider.notifier).start();
    await settle();
    expect(updater.asked, 1);
    expect(app.read(updatesProvider).newApp, '9.0.0');
    expect(app.read(updatesProvider).downloader, '2026.12.12');
    app.dispose();
    final again = container();
    addTearDown(again.dispose);
    again.read(updatesProvider.notifier).start();
    await settle();
    expect(updater.asked, 1);
  });

  test('without internet it is not counted as looked', () async {
    await prepare();
    updater.result = UpdateResult.noInternet;
    final app = container();
    addTearDown(app.dispose);
    app.read(updatesProvider.notifier).start();
    await settle();
    expect(prefs.getInt('lastUpdateCheck'), isNull);
  });

  test('history: filled when saved, kept, at most 1,000; off means nothing is kept', () async {
    await prepare();
    final dir = Directory.systemTemp.createTempSync('micbol_history');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = HistoryStore(File('${dir.path}/history.json'));
    final app = container(history: store);
    app.read(downloadsProvider.notifier).add([job('a')]);
    await settle();
    engine.saves.single.finish();
    for (var i = 0; i < 100 && app.read(historyProvider).isEmpty; i++) {
      await settle();
    }
    expect(app.read(historyProvider).single.title, info.title);
    expect(store.load().single.link.url, contains('a'));
    for (var i = 0; i < 3; i++) {
      app.read(historyProvider.notifier).add(entry('n$i'));
    }
    expect(store.load().first.title, 'n2');
    app.read(historyProvider.notifier).remove(app.read(historyProvider).first);
    expect(store.load().first.title, 'n1');

    app.read(settingsProvider.notifier).change((s) => s.copyWith(keepHistory: false));
    app.read(downloadsProvider.notifier).add([job('b')]);
    await settle();
    engine.saves.last.finish();
    await settle();
    expect(app.read(historyProvider), hasLength(3));
    app.read(historyProvider.notifier).clear();
    expect(store.file.existsSync(), isFalse);
    app.dispose();

    store.save([for (var i = 0; i < 1000; i++) entry('m$i')]);
    final full = container(history: store);
    addTearDown(full.dispose);
    full.read(historyProvider.notifier).add(entry('new'));
    expect(full.read(historyProvider), hasLength(1000));
    expect(full.read(historyProvider).first.title, 'new');
    store.file.writeAsStringSync('[{');
    expect(store.load(), isEmpty);
  });

  test('days in words', () {
    final now = DateTime(2026, 12, 30, 8);
    expect(dayText(DateTime(2026, 12, 30, 0, 5), now), 'Today 00:05');
    expect(dayText(DateTime(2026, 12, 29, 23, 59), now), 'Yesterday 23:59');
    expect(dayText(DateTime(2026, 11, 3), now), '3 Nov 2026');
  });

  group('screens at the smallest window', () {
    Future<ProviderContainer> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(700, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = container();
      addTearDown(app.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(container: app, child: const DownloaderApp()));
      await tester.pumpAndSettle();
      return app;
    }

    Future<void> tapOn(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('settings: usual choice, folder and look count at once', (tester) async {
      await prepare();
      final app = await open(tester);
      await tapOn(tester, find.byTooltip('Settings'));
      await tapOn(tester, find.text('Recommended for each video'));
      await tapOn(tester, find.text('480p').last);
      await tapOn(tester, find.text('None'));
      await tapOn(tester, find.text('English').last);
      await tapOn(tester, find.text('Change'));
      expect(find.text(r'D:\My videos'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Check now'), 200, scrollable: find.byType(Scrollable).first);
      await tapOn(tester, find.text('Same as Windows'));
      await tapOn(tester, find.text('Dark').last);
      expect(Theme.of(tester.element(find.text('App'))).brightness, Brightness.dark);
      newestApp = '9.0.0';
      await tapOn(tester, find.text('Check now'));
      expect(find.textContaining('up to date'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Version 9.0.0 is ready'), findsOneWidget);
      await tester.enterText(find.byType(TextField), link);
      await tester.pumpAndSettle();
      expect(find.text('Subtitles: English (automatic)'), findsOneWidget);
      await tester.ensureVisible(find.text('Download 480p'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download 480p'));
      await tester.pump(const Duration(milliseconds: 100)); // a moving bar never settles
      expect(engine.saves.single.folder.path, r'D:\My videos');
      expect(engine.saves.single.option.choice.subtitleLangs, 'en');
      expect(app.read(downloadsProvider).single.wish.size, 480);
      app.read(downloadsProvider.notifier).cancel(app.read(downloadsProvider).single.id);
      await tester.pumpAndSettle();
    });

    testWidgets('history: search, download again, clear asks first', (tester) async {
      await prepare();
      final app = await open(tester);
      app.read(historyProvider.notifier)
        ..add(entry('cats'))
        ..add(entry('dogs'));
      await tapOn(tester, find.byTooltip('History'));
      expect(find.textContaining('720p  ·  1 MB'), findsNWidgets(2));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
      expect(find.text('The file was moved or deleted.'), findsNWidgets(2));
      await tester.enterText(find.byType(TextField), 'CAT');
      await tester.pumpAndSettle();
      expect(find.text('dogs'), findsNothing);
      await tester.tap(find.byTooltip('Download again'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Downloads'), findsOneWidget);
      expect(engine.reads.single, contains('cats'));
      app.read(downloadsProvider.notifier).cancel(app.read(downloadsProvider).single.id);
      await tester.pumpAndSettle();
      await tapOn(tester, find.byTooltip('History'));
      await tapOn(tester, find.text('Clear all'));
      expect(find.textContaining('stay where they are'), findsOneWidget);
      await tapOn(tester, find.text('Clear'));
      expect(app.read(historyProvider), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
