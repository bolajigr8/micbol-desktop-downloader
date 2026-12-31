/// The choices shown for one video, with the exact files yt-dlp will take and their size. Pure Dart (unit-tested).
///
/// "Fast" (P-8): at the same picture size a newer format (AV1, VP9) is often half as big as H.264, so it downloads in
/// about half the time. "Plays everywhere" takes H.264 only.
library;

import 'download_choice.dart';
import 'media_info.dart';

class SaveOption {
  const SaveOption({
    required this.label,
    required this.choice,
    this.size,
    this.formats,
    this.fileBytes,
    this.downloadBytes,
    this.partSeconds,
    this.mp4 = false,
  });

  /// "1080p", "4K", "Sound only (M4A)".
  final String label;
  final DownloadChoice choice;

  /// Picture size (1080); null for sound or when not known.
  final int? size;

  /// yt-dlp format ids, e.g. "399+140"; null = let yt-dlp choose.
  final String? formats;

  /// About how big the saved file is, and how much is downloaded (null = not known).
  final int? fileBytes;
  final int? downloadBytes;

  /// Length of the part, when only a part is saved.
  final double? partSeconds;

  /// Picture and sound fit in an MP4 (yt-dlp itself would make an .mkv of VP9 + AAC, which fewer players open).
  final bool mp4;

  bool get isAudio => choice.kind == SaveKind.audio;
}

/// The size people know: 1080 for 1920×1080, 1080×1920 (a short) and 1920×804 (a wide film).
int pictureSize(int? width, int? height) {
  final h = height ?? 0;
  if (width == null || width <= 0 || h <= 0) return h;
  final short = width < h ? width : h;
  final long = width < h ? h : width;
  final size = (long * 9 / 16).round();
  final best = size > short ? size : short;
  for (final known in const [4320, 2160, 1440, 1080, 720, 480, 360, 240, 144]) {
    if ((best - known).abs() <= known * 0.07) return known;
  }
  return best;
}

String sizeName(int size) => switch (size) {
  4320 => '8K',
  2160 => '4K',
  _ => '${size}p',
};

String _family(FormatInfo f) {
  final c = f.vcodec.toLowerCase();
  if (f.isH264) return 'h264';
  if (c.startsWith('av01') || c.startsWith('av1')) return 'av1';
  if (c.startsWith('vp9') || c.startsWith('vp09')) return 'vp9';
  if (c.startsWith('hev') || c.startsWith('hvc') || c.startsWith('h265') || c.startsWith('bytevc1')) return 'hevc';
  return 'other';
}

/// AAC, or an unnamed sound that already comes in an MP4.
bool _fitsMp4(FormatInfo? sound) =>
    sound != null && (sound.isAac || (sound.acodec.isEmpty && (sound.ext == 'mp4' || sound.ext == 'm4a')));

bool _direct(FormatInfo f) => f.protocol.startsWith('http');

/// The sound to join or save: the video's own language, not the "stable volume" copy, AAC, stereo, then best.
FormatInfo? bestSound(List<FormatInfo> formats) {
  final sounds = formats.where((f) => f.audioOnly && !f.drm).toList();
  if (sounds.isEmpty) return null;
  int rank(bool good) => good ? 0 : 1;
  sounds.sort((a, b) {
    for (final d in [
      b.languagePreference.compareTo(a.languagePreference),
      rank(!a.id.contains('drc')).compareTo(rank(!b.id.contains('drc'))),
      rank(a.isAac).compareTo(rank(b.isAac)),
      rank((a.channels ?? 2) <= 2).compareTo(rank((b.channels ?? 2) <= 2)),
      rank(_direct(a)).compareTo(rank(_direct(b))),
      (b.abr ?? b.tbr ?? 0).compareTo(a.abr ?? a.tbr ?? 0),
      // yt-dlp lists the poorest first: with nothing else to go by, the later one is better.
      formats.indexOf(b).compareTo(formats.indexOf(a)),
    ]) {
      if (d != 0) return d;
    }
    return 0;
  });
  return sounds.first;
}

/// Picture choices (biggest first), then sound as M4A and MP3.
List<SaveOption> saveOptions(MediaInfo info, {required bool playsEverywhere}) {
  final seconds = info.duration ?? 0;
  final sound = bestSound(info.formats);
  final soundBytes = sound?.bytesFor(seconds);

  int? total(FormatInfo f) {
    final b = f.bytesFor(seconds);
    if (b == null || f.hasAudio || sound == null) return b;
    return soundBytes == null ? null : b + soundBytes;
  }

  final groups = <int, List<FormatInfo>>{};
  for (final f in info.formats) {
    final size = pictureSize(f.width, f.height);
    if (f.hasVideo && !f.drm && size > 0) groups.putIfAbsent(size, () => []).add(f);
  }
  if (groups.keys.any((s) => s >= 360)) groups.removeWhere((s, _) => s < 240);
  final anyH264 = groups.values.any((g) => g.any((f) => f.isH264));
  final options = <SaveOption>[];
  for (final size in groups.keys.toList()..sort((a, b) => b.compareTo(a))) {
    var files = groups[size]!;
    if (playsEverywhere && anyH264) files = files.where((f) => f.isH264).toList();
    if (files.isEmpty) continue; // e.g. 4K exists only in the newer formats
    if (files.any(_direct)) files = files.where(_direct).toList();
    // The best file of each kind, then the smallest of those: never a poor copy just because it is small.
    final best = <String, FormatInfo>{};
    for (final f in files) {
      final k = _family(f);
      if (best[k] == null || (f.tbr ?? 0) >= (best[k]!.tbr ?? 0)) best[k] = f;
    }
    // Windows needs a paid add-on for HEVC: only when there is nothing else.
    if (best.length > 1) best.remove('hevc');
    int weight(FormatInfo f) => total(f) ?? f.bytesFor(seconds) ?? 1 << 62;
    final picks = best.values.toList()..sort((a, b) => weight(a).compareTo(weight(b)));
    final pick = picks.first;
    options.add(
      SaveOption(
        label: sizeName(size),
        size: size,
        choice: DownloadChoice(quality: _qualityFor(size), phoneFriendly: playsEverywhere),
        formats: _ids([pick, if (!pick.hasAudio && sound != null) sound]),
        fileBytes: total(pick),
        downloadBytes: total(pick),
        mp4: !pick.hasAudio && _family(pick) != 'other' && _fitsMp4(sound),
      ),
    );
  }
  final hasPicture = info.formats.any((f) => f.hasVideo);
  if (options.isEmpty && (hasPicture || info.formats.isEmpty)) {
    options.add(
      SaveOption(
        label: 'Video',
        choice: DownloadChoice(quality: VideoQuality.best, phoneFriendly: playsEverywhere),
      ),
    );
  }

  // Sound: the sound file, or the smallest ready-made video when a site has no separate sound.
  final withSound = info.formats.where((f) => f.hasVideo && f.hasAudio && !f.drm).toList()
    ..sort((a, b) => (a.bytesFor(seconds) ?? 1 << 62).compareTo(b.bytesFor(seconds) ?? 1 << 62));
  final source = sound ?? (withSound.isEmpty ? null : withSound.first);
  if (source != null || info.formats.isEmpty) {
    for (final format in const [AudioFormat.m4a, AudioFormat.mp3]) {
      final choice = DownloadChoice(kind: SaveKind.audio, audioFormat: format);
      options.add(
        SaveOption(
          label: 'Sound only (${format.label})',
          choice: choice,
          formats: source == null ? null : _ids([source]),
          fileBytes: format == AudioFormat.m4a && sound != null && sound.isAac
              ? soundBytes
              : (seconds <= 0 ? null : (audioKbpsOf(choice) * 1000 / 8 * seconds).round()),
          downloadBytes: source?.bytesFor(seconds),
        ),
      );
    }
  }
  return options;
}

VideoQuality _qualityFor(int size) =>
    VideoQuality.values.firstWhere((q) => q.height != null && q.height! <= size, orElse: () => VideoQuality.smallest);

/// "399+140"; null when an id has signs that mean something else to yt-dlp.
String? _ids(List<FormatInfo> formats) =>
    formats.every((f) => RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(f.id)) ? formats.map((f) => f.id).join('+') : null;

/// The choice to mark as recommended: the first one that is no bigger than [size] (or sound).
SaveOption? recommendedOption(List<SaveOption> options, {required bool sound, int? size}) {
  if (options.isEmpty) return null;
  if (sound) return options.firstWhere((o) => o.isAudio, orElse: () => options.first);
  final videos = options.where((o) => !o.isAudio).toList();
  if (videos.isEmpty) return options.first;
  return videos.firstWhere((o) => (o.size ?? 0) <= (size ?? 1080), orElse: () => videos.last);
}
