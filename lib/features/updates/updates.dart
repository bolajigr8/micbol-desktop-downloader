import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/tools/github_release.dart';
import '../../core/tools/ytdlp_update.dart';
import '../settings/settings.dart';

/// The same as in pubspec.yaml (a test compares them).
const String appVersion = '1.0.0';

/// Set in main; null (in tests) = no updates.
final updaterProvider = Provider<YtDlpUpdater?>((ref) => null);

/// Asks for the newest version of the app.
final latestAppProvider = Provider<Future<String?> Function()>(
  (ref) =>
      () => latestVersion(appReleases),
);

class UpdatesState {
  const UpdatesState({this.newApp, this.checking = false, this.message, this.downloader});

  /// A newer version of the app that can be fetched.
  final String? newApp;
  final bool checking;

  /// What "Check now" found.
  final String? message;

  /// The version of yt-dlp in use.
  final String? downloader;

  UpdatesState copyWith({String? Function()? newApp, bool? checking, String? message, String? downloader}) =>
      UpdatesState(
        newApp: newApp == null ? this.newApp : newApp(),
        checking: checking ?? this.checking,
        message: message ?? this.message,
        downloader: downloader ?? this.downloader,
      );
}

final updatesProvider = NotifierProvider<UpdatesController, UpdatesState>(UpdatesController.new);

class UpdatesController extends Notifier<UpdatesState> {
  static const String _lastKey = 'lastUpdateCheck';
  Timer? _timer;
  DateTime? _askedAfterFailure;

  @override
  UpdatesState build() {
    ref.onDispose(() => _timer?.cancel());
    return const UpdatesState();
  }

  /// From main: once a day, also when the app stays open for days.
  void start() {
    unawaited(_showVersion());
    unawaited(_daily());
    _timer ??= Timer.periodic(const Duration(hours: 1), (_) => _daily());
  }

  Future<void> _showVersion() async {
    final version = await ref.read(updaterProvider)?.currentVersion();
    if (ref.mounted && version != null) state = state.copyWith(downloader: version);
  }

  Future<void> _daily() async {
    if (!ref.read(settingsProvider).updates || state.checking) return;
    final now = DateTime.now();
    final last = DateTime.fromMillisecondsSinceEpoch(ref.read(prefsProvider)?.getInt(_lastKey) ?? 0);
    // A date in the future (the PC's clock was wrong) counts as long ago.
    if (!last.isAfter(now) && now.difference(last) < const Duration(hours: 24)) return;
    await _check();
  }

  /// Returns what happened with yt-dlp.
  Future<UpdateResult> _check() async {
    state = state.copyWith(checking: true);
    final result = await ref.read(updaterProvider)?.update() ?? UpdateResult.failed;
    var online = result != UpdateResult.noInternet;
    if (online) {
      try {
        final newest = await ref.read(latestAppProvider)();
        if (ref.mounted) {
          state = state.copyWith(newApp: () => newest != null && isNewer(newest, appVersion) ? newest : null);
        }
      } on IOException {
        online = false;
      }
    }
    if (!ref.mounted) return result;
    // Without internet it is tried again an hour later.
    if (online) unawaited(ref.read(prefsProvider)?.setInt(_lastKey, DateTime.now().millisecondsSinceEpoch));
    state = state.copyWith(checking: false);
    await _showVersion();
    return online ? result : UpdateResult.noInternet;
  }

  /// "Check now" in Settings.
  Future<void> checkNow() async {
    if (state.checking) return;
    final result = await _check();
    if (!ref.mounted) return;
    state = state.copyWith(
      message: switch (result) {
        UpdateResult.updated => 'The downloader was updated.',
        UpdateResult.alreadyNewest => 'The downloader is up to date.',
        UpdateResult.noInternet => "Can't reach the internet. Try again later.",
        UpdateResult.failed => "The newest downloader couldn't be used. The one you have goes on working.",
      },
    );
  }

  /// A download failed because the site changed: true when a newer yt-dlp was just put in, so trying again makes sense.
  /// Asked at most once an hour; downloads that fail together share one update.
  Future<bool> helpsAfterFailure() async {
    final updater = ref.read(updaterProvider);
    if (updater == null || !ref.read(settingsProvider).updates) return false;
    final before = _askedAfterFailure;
    if (before != null && DateTime.now().difference(before) < const Duration(hours: 1) && _shared == null) return false;
    _askedAfterFailure = DateTime.now();
    final result = await (_shared ??= updater.update().whenComplete(() => _shared = null));
    if (ref.mounted) await _showVersion();
    return result == UpdateResult.updated;
  }

  Future<UpdateResult>? _shared;

  void hideNewApp() => state = state.copyWith(newApp: () => null);
}
