import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/download/download_choice.dart';
import '../../core/download/save_options.dart';

/// Set in main. Null: settings can't be kept (a damaged file) and count until the app closes.
final prefsProvider = Provider<SharedPreferences?>((ref) => null);

/// What is chosen for a new link.
enum UsualChoice {
  recommended('Recommended for each video'),
  p2160('4K', size: 2160),
  p1080('1080p', size: 1080),
  p720('720p', size: 720),
  p480('480p', size: 480),
  p360('360p', size: 360),
  m4a('Sound only (M4A)', sound: AudioFormat.m4a),
  mp3('Sound only (MP3)', sound: AudioFormat.mp3);

  const UsualChoice(this.label, {this.size, this.sound});

  final String label;
  final int? size;
  final AudioFormat? sound;

  /// The matching option (the next smaller size when a video doesn't have it); null for [recommended].
  SaveOption? of(List<SaveOption> options) {
    if (sound != null) return options.where((o) => o.isAudio && o.choice.audioFormat == sound).firstOrNull;
    return size == null ? null : recommendedOption(options, sound: false, size: size);
  }
}

class AppSettings {
  const AppSettings({
    this.folder,
    this.askFolder = true,
    this.usual = UsualChoice.recommended,
    this.playsEverywhere = false,
    this.subtitles,
    this.atOnce = 2,
    this.look = ThemeMode.system,
    this.keepHistory = true,
    this.updates = true,
  });

  /// Anything missing or strange becomes the normal value.
  factory AppSettings.fromJson(Map<String, Object?> j) => AppSettings(
    folder: j['folder'] is String ? j['folder']! as String : null,
    askFolder: j['askFolder'] != false,
    usual: UsualChoice.values.asNameMap()[j['usual']] ?? UsualChoice.recommended,
    playsEverywhere: j['everywhere'] == true,
    subtitles: j['subtitles'] is String ? j['subtitles']! as String : null,
    atOnce: j['atOnce'] is int ? (j['atOnce']! as int).clamp(1, 3) : 2,
    look: ThemeMode.values.asNameMap()[j['look']] ?? ThemeMode.system,
    keepHistory: j['history'] != false,
    updates: j['updates'] != false,
  );

  /// Null = "MICBOL Downloader" in the Downloads folder.
  final String? folder;

  /// Ask where to save at every download; [folder] is then the one chosen last.
  final bool askFolder;
  final UsualChoice usual;
  final bool playsEverywhere;

  /// Language code; null = none.
  final String? subtitles;

  /// Downloads at the same time (1-3).
  final int atOnce;
  final ThemeMode look;
  final bool keepHistory;

  /// Look for a newer yt-dlp and a newer app by itself.
  final bool updates;

  AppSettings copyWith({
    String? Function()? folder,
    bool? askFolder,
    UsualChoice? usual,
    bool? playsEverywhere,
    String? Function()? subtitles,
    int? atOnce,
    ThemeMode? look,
    bool? keepHistory,
    bool? updates,
  }) => AppSettings(
    folder: folder == null ? this.folder : folder(),
    askFolder: askFolder ?? this.askFolder,
    usual: usual ?? this.usual,
    playsEverywhere: playsEverywhere ?? this.playsEverywhere,
    subtitles: subtitles == null ? this.subtitles : subtitles(),
    atOnce: atOnce ?? this.atOnce,
    look: look ?? this.look,
    keepHistory: keepHistory ?? this.keepHistory,
    updates: updates ?? this.updates,
  );

  Map<String, Object?> toJson() => {
    'folder': folder,
    'askFolder': askFolder,
    'usual': usual.name,
    'everywhere': playsEverywhere,
    'subtitles': subtitles,
    'atOnce': atOnce,
    'look': look.name,
    'history': keepHistory,
    'updates': updates,
  };
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  static const String _key = 'settings';

  @override
  AppSettings build() {
    try {
      final text = ref.watch(prefsProvider)?.getString(_key);
      return text == null ? const AppSettings() : AppSettings.fromJson((jsonDecode(text) as Map).cast());
    } on Object {
      return const AppSettings();
    }
  }

  void change(AppSettings Function(AppSettings now) edit) {
    state = edit(state);
    final prefs = ref.read(prefsProvider);
    if (prefs != null) unawaited(prefs.setString(_key, jsonEncode(state.toJson())));
  }
}
