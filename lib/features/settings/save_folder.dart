import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../downloads/downloads_controller.dart';
import 'settings.dart';

/// Windows' own "choose a folder" window, opened at the folder used last.
final chooseFolderProvider = Provider<Future<String?> Function(String? now)>(
  (ref) =>
      (now) async => getDirectoryPath(initialDirectory: await _nearest(now), confirmButtonText: 'Save here'),
);

/// The folder itself or the closest one above it that is there (the normal folder is only made by the first download).
Future<String?> _nearest(String? path) async {
  var folder = path;
  while (folder != null && !await Directory(folder).exists()) {
    final above = p.dirname(folder);
    folder = above == folder ? null : above; // null: e.g. a USB stick that was taken out
  }
  return folder;
}

/// Where new downloads go: asks when Settings say so, and remembers the answer for the next time. Null: the person
/// closed the window, so nothing is downloaded.
Future<String?> askSaveFolder(WidgetRef ref) async {
  final now = (await ref.read(saveFolderProvider.future)).path;
  if (!ref.context.mounted) return null;
  if (!ref.read(settingsProvider).askFolder) return now;
  final settings = ref.read(settingsProvider.notifier);
  final chosen = await ref.read(chooseFolderProvider)(now);
  if (chosen != null && chosen != now) settings.change((s) => s.copyWith(folder: () => chosen));
  return chosen;
}
