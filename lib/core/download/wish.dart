/// What the person asked for, apart from any one video: it is kept on disk and used for every video of a playlist.
/// Pure Dart (unit-tested).
library;

import 'download_choice.dart';
import 'media_info.dart';
import 'save_options.dart';

class Wish {
  const Wish({
    required this.kind,
    this.size,
    this.audioFormat = AudioFormat.m4a,
    this.playsEverywhere = false,
    this.from,
    this.to,
    this.subtitles,
  });

  factory Wish.fromJson(Map<String, Object?> j) => Wish(
    kind: SaveKind.values.byName(j['kind']! as String),
    size: j['size'] as int?,
    audioFormat: AudioFormat.values.byName(j['audio']! as String),
    playsEverywhere: j['everywhere'] == true,
    from: _seconds(j['from']),
    to: _seconds(j['to']),
    subtitles: j['subtitles'] as String?,
  );

  final SaveKind kind;

  /// Picture size: this or the next smaller one. Null = not known (the site gave no sizes).
  final int? size;
  final AudioFormat audioFormat;
  final bool playsEverywhere;

  /// Only a part of the video.
  final Duration? from;
  final Duration? to;

  /// Language code, or null for none.
  final String? subtitles;

  bool get isPart => from != null || to != null;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'size': size,
    'audio': audioFormat.name,
    'everywhere': playsEverywhere,
    'from': from?.inSeconds,
    'to': to?.inSeconds,
    'subtitles': subtitles,
  };

  /// "720p · 1:00–2:30".
  String get summary => [
    if (kind == SaveKind.audio) 'Sound (${audioFormat.label})' else size == null ? 'Video' : sizeName(size!),
    if (isPart) '${clockOf(from ?? Duration.zero)}–${to == null ? 'end' : clockOf(to)}',
  ].join(' · ');

  /// Put after the title, so a part and the whole video have different names.
  String get nameEnd =>
      isPart ? ' (${clockOf(from ?? Duration.zero)}-${to == null ? 'end' : clockOf(to)})'.replaceAll(':', '.') : '';
}

Duration? _seconds(Object? v) => v is int ? Duration(seconds: v) : null;

/// The files to take from [info] for [wish]; null when it has nothing to save.
SaveOption? optionFor(Wish wish, MediaInfo info) {
  final options = saveOptions(info, playsEverywhere: wish.playsEverywhere);
  final sounds = options.where((o) => o.isAudio && o.choice.audioFormat == wish.audioFormat);
  final videos = options.where((o) => !o.isAudio).toList();
  final SaveOption? base;
  if (wish.kind == SaveKind.audio || videos.isEmpty) {
    base = sounds.firstOrNull;
  } else {
    base = videos.firstWhere((o) => (o.size ?? 0) <= (wish.size ?? 1 << 30), orElse: () => videos.last);
  }
  if (base == null) return null;
  final whole = info.duration ?? 0;
  final seconds = wish.isPart
      ? ((wish.to?.inSeconds ?? whole) - (wish.from?.inSeconds ?? 0)).toDouble().clamp(1, double.infinity)
      : whole;
  final share = wish.isPart && whole > 0 ? (seconds / whole).clamp(0, 1) : 1;
  final language = base.isAudio ? null : subtitleCode(info, wish.subtitles);
  return SaveOption(
    label: base.label,
    size: base.size,
    formats: base.formats,
    fileBytes: base.fileBytes == null ? null : (base.fileBytes! * share).round(),
    downloadBytes: base.downloadBytes == null ? null : (base.downloadBytes! * share).round(),
    mp4: base.mp4,
    partSeconds: wish.isPart && seconds < double.infinity ? seconds.toDouble() : null,
    choice: base.choice.copyWith(
      from: () => wish.from,
      to: () => wish.to,
      subtitles: language == null ? Subtitles.off : Subtitles.auto,
      subtitleLangs: language,
    ),
  );
}

/// The code this video has for [wanted] ("en" also finds "en-GB"): written ones first. Null when there is none.
String? subtitleCode(MediaInfo info, String? wanted) {
  if (wanted == null) return null;
  for (final have in [info.subtitles, info.autoSubtitles]) {
    if (have.containsKey(wanted)) return wanted;
    for (final code in have.keys) {
      if (code.startsWith('$wanted-')) return code;
    }
  }
  return null;
}

/// "1-5, 8, 10-" or "-3" (the last three) → the numbers, out of [count]. Check with itemsProblem() first.
Set<int> pickedItems(String text, int count) {
  final out = <int>{};
  for (final part in text.split(',').map((p) => p.replaceAll(' ', '')).where((p) => p.isNotEmpty)) {
    final m = RegExp(r'^(\d*)([-:]?)(\d*)$').firstMatch(part);
    if (m == null) continue;
    final a = int.tryParse(m.group(1)!);
    final b = int.tryParse(m.group(3)!);
    final range = m.group(2)!.isNotEmpty;
    final (first, last) = switch ((a, range, b)) {
      (final int a, false, _) => (a, a),
      (final int a, true, final int? b) => (a, b ?? count),
      (null, true, final int b) => (count - b + 1, count),
      _ => (1, 0),
    };
    for (var i = first < 1 ? 1 : first; i <= last && i <= count; i++) {
      out.add(i);
    }
  }
  return out;
}

/// {1,2,3,8} → "1-3, 8".
String itemsText(Set<int> items) {
  final sorted = items.toList()..sort();
  final parts = <String>[];
  for (var i = 0; i < sorted.length; i++) {
    final start = sorted[i];
    while (i + 1 < sorted.length && sorted[i + 1] == sorted[i] + 1) {
      i++;
    }
    parts.add(sorted[i] == start ? '$start' : '$start-${sorted[i]}');
  }
  return parts.join(', ');
}
