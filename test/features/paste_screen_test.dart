import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/progress.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';
import 'package:micbol_downloader/features/downloads/job.dart';
import 'package:micbol_downloader/features/settings/save_folder.dart';
import 'package:micbol_downloader/features/settings/settings.dart';

import 'fake_engine.dart';

const link = 'https://www.youtube.com/watch?v=abc';
const inList = 'https://www.youtube.com/watch?v=abc&list=PL1';

Map<String, Object?> video(String id, int h, String codec, int mb) => {
  'format_id': id,
  'height': h,
  'vcodec': codec,
  'acodec': 'none',
  'protocol': 'https',
  'filesize': mb * 1048576,
  'tbr': mb,
};

final info = MediaInfo.fromJson({
  'title': 'A very long title that goes on and on so it needs two lines on a small window, and then some more words',
  'uploader': 'Someone',
  'duration': 600,
  'formats': [
    {'format_id': '140', 'vcodec': 'none', 'acodec': 'mp4a.40.2', 'protocol': 'https', 'filesize': 10 * 1048576},
    for (final h in [240, 360, 480, 720, 1080, 1440, 2160]) video('a$h', h, 'av01', h ~/ 10),
    for (final h in [360, 720, 1080]) video('h$h', h, 'avc1', h ~/ 5),
  ],
  'automatic_captions': {
    'en': [
      {'name': 'English'},
    ],
  },
});

MediaInfo playlist(int count) => MediaInfo.fromJson({
  '_type': 'playlist',
  'title': 'My list',
  'entries': [
    for (var i = 1; i <= count; i++)
      {'id': 'v$i', 'title': i == 2 ? '[Private video]' : 'Video $i', 'url': 'https://youtu.be/v$i', 'duration': 60},
  ],
});

/// Keeps nothing on disk (real files don't work in a widget test's clock).
class NoStore implements JobStore {
  @override
  List<DownloadJob> load() => const [];
  @override
  void save(List<DownloadJob> jobs) {}
  @override
  File get file => throw UnimplementedError();
}

void main() {
  late FakeEngine engine;
  var listLength = 3;

  /// The answer of the "choose a folder" window, and where it was opened.
  late String? Function(String? now) chooses;
  final openedAt = <String?>[];

  Future<void> open(WidgetTester tester) async {
    engine = FakeEngine((_, {required wholeList}) => wholeList ? playlist(listLength) : info);
    openedAt.clear();
    chooses = (now) => now;
    tester.view.physicalSize = const Size(700, 520); // the smallest window
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineProvider.overrideWithValue(engine),
          jobStoreProvider.overrideWithValue(NoStore()),
          saveFolderProvider.overrideWith(
            (ref) => Directory(ref.watch(settingsProvider.select((s) => s.folder)) ?? r'C:\Saved'),
          ),
          chooseFolderProvider.overrideWithValue((now) async {
            openedAt.add(now);
            return chooses(now);
          }),
        ],
        child: const DownloaderApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A few frames only: a moving bar never settles.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await frames(tester);
    await tester.tap(finder);
    await frames(tester);
  }

  Future<void> paste(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.byType(TextField).first);
    await tester.enterText(find.byType(TextField).first, text);
    await frames(tester);
  }

  testWidgets('paste → choose → it joins the list, and a new link can be pasted', (tester) async {
    await open(tester);
    await paste(tester, 'look: $link');
    expect(find.textContaining('Recommended'), findsOneWidget);
    expect(find.text('118 MB'), findsOneWidget); // 108 + 10
    await tapOn(tester, find.text('720p'));
    await tapOn(tester, find.text('Download 720p'));
    expect(engine.saves.single.option.formats, 'a720+140');
    expect(engine.reads, hasLength(1));
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('Fast'), findsNothing);

    engine.saves.single.onProgress(
      const DownloadProgress(
        fraction: 0.5,
        bytes: 1048576,
        totalBytes: 2097152,
        speed: 1048576,
        left: Duration(seconds: 65),
      ),
    );
    await frames(tester);
    expect(find.text('720p  ·  50%  ·  1 MB of 2 MB  ·  1 MB/s  ·  1 min 5 s left'), findsOneWidget);
    engine.saves.single.onWaiting!(true);
    await frames(tester);
    expect(find.textContaining('Waiting for the internet'), findsOneWidget);

    await paste(tester, 'https://youtu.be/other');
    await tapOn(tester, find.text('Download 1080p'));
    expect(engine.saves, hasLength(2));
    engine.saves.first.finish();
    await frames(tester);
    expect(find.text('720p  ·  Saved'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every download asks where to save, starting at the last folder; closing the window saves nothing', (
    tester,
  ) async {
    await open(tester);
    await paste(tester, link);
    chooses = (_) => null;
    await tapOn(tester, find.text('Download 1080p'));
    expect(engine.saves, isEmpty);
    expect(find.text('Download 1080p'), findsOneWidget); // still there to try again
    chooses = (_) => r'D:\Films';
    await tapOn(tester, find.text('Download 1080p'));
    chooses = (_) => r'E:\Music';
    await paste(tester, 'https://youtu.be/other');
    await tapOn(tester, find.text('Download 1080p'));
    expect(openedAt, [r'C:\Saved', r'C:\Saved', r'D:\Films']);
    expect(engine.saves.map((s) => s.folder.path), [r'D:\Films', r'E:\Music']);

    // Switched off: straight to the last folder. A waiting download keeps its own.
    final app = ProviderScope.containerOf(tester.element(find.byType(TextField).first));
    app.read(settingsProvider.notifier).change((s) => s.copyWith(askFolder: false));
    await paste(tester, 'https://youtu.be/third');
    await tapOn(tester, find.text('Download 1080p'));
    expect(openedAt, hasLength(3));
    app.read(settingsProvider.notifier).change((s) => s.copyWith(folder: () => r'F:\Later'));
    engine.saves.first.finish();
    await frames(tester);
    expect(engine.saves.last.folder.path, r'E:\Music');
    final kept = DownloadJob.fromJson(app.read(downloadsProvider).last.toJson())!;
    expect(kept.saveIn, r'E:\Music');
  });

  testWidgets('there is room under the Download button', (tester) async {
    await open(tester);
    await paste(tester, link);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await frames(tester);
    final button = find.ancestor(of: find.text('Download 1080p'), matching: find.byType(FilledButton));
    expect(520 - tester.getBottomLeft(button).dy, greaterThanOrEqualTo(24));
  });

  testWidgets('Plays everywhere takes H.264 and keeps the chosen size', (tester) async {
    await open(tester);
    await paste(tester, link);
    await tapOn(tester, find.text('720p'));
    await tapOn(tester, find.text('Plays everywhere'));
    expect(find.text('4K'), findsNothing);
    await tapOn(tester, find.text('Download 720p'));
    expect(engine.saves.single.option.formats, 'h720+140');
  });

  testWidgets('only a part, with subtitles; wrong times switch the button off', (tester) async {
    await open(tester);
    await paste(tester, link);
    await tapOn(tester, find.text('Only a part, subtitles'));
    await tester.enterText(find.widgetWithText(TextFormField, 'From'), '1:00');
    await tester.enterText(find.widgetWithText(TextFormField, 'To'), '0:30');
    await frames(tester);
    expect(find.text('The end must be after the start'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.ancestor(of: find.text('Download 1080p'), matching: find.byType(FilledButton)))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'To'), '1:30');
    await frames(tester);
    await tapOn(tester, find.byType(DropdownMenu<String?>));
    await tester.tap(find.text('English (automatic)').last);
    await frames(tester);
    await tapOn(tester, find.text('Download 1080p'));
    final choice = engine.saves.single.option.choice;
    expect((choice.from, choice.to), (const Duration(minutes: 1), const Duration(seconds: 90)));
    expect(choice.subtitleLangs, 'en');
  });

  testWidgets('a playlist: pick some, numbered, in its own folder', (tester) async {
    await open(tester);
    await paste(tester, inList);
    await tapOn(tester, find.text('Whole list'));
    expect(find.text('3 videos'), findsOneWidget);
    expect(find.text('Download 2 videos'), findsOneWidget); // one is private
    await tapOn(tester, find.textContaining('3.  Video 3'));
    expect(find.text('Download 1 video'), findsOneWidget);
    await tapOn(tester, find.text('All'));
    await tapOn(tester, find.text('Download 2 videos'));
    expect(engine.saves.map((s) => s.start), ['01 ', '03 ']);
    expect(engine.saves.first.folder.path, r'C:\Saved\My list');
    expect(engine.saves.first.option.formats, 'a720+140');
  });

  testWidgets('more than 50 videos: asks first', (tester) async {
    listLength = 60;
    addTearDown(() => listLength = 3);
    await open(tester);
    await paste(tester, 'https://www.youtube.com/playlist?list=PL1');
    await tapOn(tester, find.text('Download 59 videos'));
    expect(find.text('Download 59 videos?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await frames(tester);
    expect(engine.saves, isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Which ones'), 'abc');
    await frames(tester);
    expect(find.text('Use numbers like 1-5, 8, 10-'), findsOneWidget);
    expect(find.text('Download 0 videos'), findsOneWidget);
  });

  testWidgets('problems are told in kind words, and Try again works', (tester) async {
    await open(tester);
    engine.readFails = FailureKind.private;
    await paste(tester, link);
    expect(find.text('This video is private.'), findsOneWidget);
    engine.readFails = null;
    await tapOn(tester, find.text('Try again'));
    await tapOn(tester, find.text('Download 1080p'));
    engine.saves.single.fail(FailureKind.storageFull);
    await frames(tester);
    expect(find.textContaining('not enough free space'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Try again'));
    expect(engine.saves, hasLength(2));
    await tapOn(tester, find.byTooltip('Pause'));
    expect(find.textContaining('Paused'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Cancel'));
    expect(find.text('Downloads'), findsNothing);
  });

  testWidgets('Ctrl+V anywhere pastes; text without a link does nothing', (tester) async {
    await open(tester);
    await paste(tester, 'hello');
    expect(find.text('Paste a link'), findsOneWidget);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' ? {'text': link} : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    FocusManager.instance.primaryFocus?.unfocus();
    await frames(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await frames(tester);
    expect(engine.reads, hasLength(1));
  });
}
