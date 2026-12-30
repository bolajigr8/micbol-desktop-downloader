/// Reads yt-dlp's lines into one overall progress. Pure Dart (unit-tested).
library;

/// The marks are ours, so a video title can never be mistaken for a progress line.
const String _progressMark = 'MBPROGRESS|';
const String _workMark = 'MBWORK|';
const String _fileMark = 'MBFILE|';

/// Options that make yt-dlp print the lines this file reads.
const List<String> progressArgs = [
  '--no-simulate',
  '--no-quiet',
  '--progress',
  '--newline',
  '--progress-delta',
  '0.25',
  '--progress-template',
  'download:$_progressMark%(info.format_id)s|%(progress.status)s|%(progress.downloaded_bytes)s|'
      '%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s',
  '--progress-template',
  'postprocess:$_workMark%(progress.status)s',
  '--print',
  'after_move:$_fileMark%(filepath)s',
];

class DownloadProgress {
  const DownloadProgress({
    this.fraction,
    this.bytes = 0,
    this.totalBytes,
    this.speed,
    this.left,
    this.finishing = false,
  });

  /// 0–1; null when the size is not known.
  final double? fraction;
  final int bytes;
  final int? totalBytes;

  /// Bytes per second.
  final double? speed;
  final Duration? left;

  /// Joining picture and sound, converting, writing the title.
  final bool finishing;
}

/// Picture and sound are separate files: they are added up so the bar goes from 0 to 100% once.
class ProgressReader {
  ProgressReader({this.expectedBytes, this.partSeconds});

  final int? expectedBytes;

  /// Saving a part: ffmpeg downloads it and only says how far it is in time.
  final double? partSeconds;
  static final RegExp _time = RegExp(r'\btime=(\d+):(\d+):(\d+(?:\.\d+)?)');
  final Map<String, int> _files = {};
  final Map<String, int> _totals = {};
  double? _speed;
  bool _finishing = false;

  /// The finished file, when yt-dlp has said its name.
  String? file;

  /// The new progress, or null when [line] says nothing about it.
  DownloadProgress? read(String line) {
    final text = line.trim();
    if (text.startsWith(_fileMark)) {
      file = text.substring(_fileMark.length);
      return null;
    }
    if (text.startsWith(_workMark)) {
      if (_files.isEmpty) return null;
      _finishing = true;
      return _now();
    }
    if (partSeconds != null && !_finishing) {
      final m = _time.firstMatch(text);
      if (m != null) {
        final at = int.parse(m.group(1)!) * 3600 + int.parse(m.group(2)!) * 60 + double.parse(m.group(3)!);
        final share = (at / partSeconds!).clamp(0, 1).toDouble();
        return DownloadProgress(
          fraction: share,
          bytes: ((expectedBytes ?? 0) * share).round(),
          totalBytes: expectedBytes,
        );
      }
    }
    if (!text.startsWith(_progressMark)) return null;
    final p = text.substring(_progressMark.length).split('|');
    if (p.length < 6) return null;
    double? n(int i) => double.tryParse(p[i]);
    final total = n(3) ?? n(4);
    final done = n(2) ?? (p[1] == 'finished' ? total : null);
    if (done != null) _files[p[0]] = done.round();
    if (total != null) _totals[p[0]] = total.round();
    final speed = n(5);
    if (speed != null && speed > 0) _speed = _speed == null ? speed : _speed! * 0.8 + speed * 0.2;
    _finishing = false;
    return _now();
  }

  DownloadProgress _now() {
    final done = _files.values.fold(0, (a, b) => a + b);
    final known = _totals.values.fold(0, (a, b) => a + b);
    var total = expectedBytes ?? known;
    if (known > total) total = known;
    if (done > total) total = done;
    final left = total - done;
    return DownloadProgress(
      fraction: _finishing ? null : (total <= 0 ? null : (done / total).clamp(0, 1).toDouble()),
      bytes: done,
      totalBytes: total <= 0 ? null : total,
      speed: _finishing ? null : _speed,
      left: _finishing || _speed == null || total <= 0 ? null : Duration(seconds: (left / _speed!).ceil()),
      finishing: _finishing,
    );
  }
}
