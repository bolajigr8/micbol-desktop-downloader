import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/progress.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:micbol_downloader/features/paste/download_controller.dart';

const link = 'https://www.youtube.com/watch?v=abc';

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
});

/// Pretends to be the engine; the test decides when things happen.
class FakeEngine implements DownloadEngine {
  FailureKind? readFails;
  FailureKind? downloadFails;
  int reads = 0;
  SaveOption? asked;
  void Function(DownloadProgress)? progress;
  Completer<File>? finish;

  @override
  Future<Reading> read(FoundLink link, {required CancelToken cancel}) async {
    reads++;
    if (readFails != null) throw DownloadFailure(readFails!);
    return Reading(link, info, File('none.json'));
  }

  @override
  Future<File> download(
    Reading reading,
    SaveOption option,
    Directory saveFolder, {
    required CancelToken cancel,
    required void Function(DownloadProgress) onProgress,
  }) {
    asked = option;
    progress = onProgress;
    final done = finish = Completer<File>();
    if (downloadFails != null) done.completeError(DownloadFailure(downloadFails!));
    unawaited(
      cancel.whenCancelled.then((_) {
        if (!done.isCompleted) done.completeError(const DownloadFailure(FailureKind.cancelled));
      }),
    );
    return done.future;
  }

  @override
  Future<void> forget(Reading reading) async {}

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeEngine engine;

  Future<void> open(WidgetTester tester) async {
    engine = FakeEngine();
    tester.view.physicalSize = const Size(700, 520); // the smallest window
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          engineProvider.overrideWith((ref) => engine),
          saveFolderProvider.overrideWith((ref) => Directory(r'C:\Saved')),
        ],
        child: const DownloaderApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump();
  }

  Future<void> openChoices(WidgetTester tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'look: $link');
    await tester.pumpAndSettle();
  }

  testWidgets('paste → choices → progress → saved', (tester) async {
    await openChoices(tester);
    expect(find.textContaining('Recommended'), findsOneWidget);
    expect(find.text('Download 1080p'), findsOneWidget);
    expect(find.text('118 MB'), findsOneWidget); // 108 + 10

    await tapText(tester, '720p');
    await tapText(tester, 'Download 720p');
    expect(engine.asked!.formats, 'a720+140');
    engine.progress!(
      const DownloadProgress(
        fraction: 0.5,
        bytes: 1048576,
        totalBytes: 2097152,
        speed: 1048576,
        left: Duration(seconds: 65),
      ),
    );
    await tester.pump();
    expect(find.text('Saving 720p  50%'), findsOneWidget);
    expect(find.textContaining('1 min 5 s left'), findsOneWidget);

    engine.finish!.complete(File(r'C:\Saved\A.mp4'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text(r'C:\Saved\A.mp4'), findsOneWidget);
    expect(engine.reads, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Plays everywhere takes H.264 and keeps the chosen size', (tester) async {
    await openChoices(tester);
    await tapText(tester, '720p');
    await tapText(tester, 'Plays everywhere');
    await tester.pumpAndSettle();
    expect(find.text('4K'), findsNothing);
    await tapText(tester, 'Download 720p');
    expect(engine.asked!.formats, 'h720+140');
  });

  testWidgets('Cancel goes back to the choices', (tester) async {
    await openChoices(tester);
    await tapText(tester, 'Download 1080p');
    expect(find.text('Starting…'), findsOneWidget);
    await tester.tap(find.text('Cancel')); // no pumpAndSettle here: the bar keeps moving
    await tester.pumpAndSettle();
    expect(find.text('Download 1080p'), findsOneWidget);
  });

  testWidgets('a problem is told in kind words, and Try again works', (tester) async {
    await open(tester);
    engine.readFails = FailureKind.private;
    await tester.enterText(find.byType(TextField), link);
    await tester.pumpAndSettle();
    expect(find.text('This video is private.'), findsOneWidget);
    engine.readFails = null;
    await tapText(tester, 'Try again');
    await tester.pumpAndSettle();
    expect(find.text('Download 1080p'), findsOneWidget);

    engine.downloadFails = FailureKind.storageFull;
    await tapText(tester, 'Download 1080p');
    await tester.pumpAndSettle();
    expect(find.textContaining('not enough free space'), findsOneWidget);
    await tapText(tester, 'Pick another choice');
    await tester.pumpAndSettle();
    expect(find.text('Download 1080p'), findsOneWidget);
  });

  testWidgets('a whole playlist is not read yet; text without a link does nothing', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pumpAndSettle();
    expect(find.text('Paste a link'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'https://www.youtube.com/playlist?list=PL1');
    await tester.pumpAndSettle();
    expect(find.textContaining('whole list or channel'), findsOneWidget);
    expect(engine.reads, 0);
  });

  testWidgets('Ctrl+V anywhere pastes', (tester) async {
    await open(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' ? {'text': link} : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(engine.reads, 1);
    expect(find.text('Download 1080p'), findsOneWidget);
  });
}
