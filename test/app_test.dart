import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/app/app.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';

void main() {
  for (final look in Brightness.values) {
    testWidgets('the app opens on "Paste a link" at the smallest window size (${look.name})', (tester) async {
      tester.view.physicalSize = const Size(700, 520);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.platformBrightnessTestValue = look;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [workFolderProvider.overrideWithValue(Directory(r'Q:\none'))],
          child: const DownloaderApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paste a link'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(Theme.of(tester.element(find.byType(Scaffold))).brightness, look);
      expect(tester.takeException(), isNull);
    });
  }
}
