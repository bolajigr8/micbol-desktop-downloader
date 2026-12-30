import 'dart:convert';
import 'dart:io';

import '../../core/download/failure.dart';
import '../../core/download/progress.dart';
import '../../core/download/sites.dart';
import '../../core/download/wish.dart';

enum JobStatus {
  queued,
  running,

  /// The internet is gone: goes on by itself when it is back.
  waitingInternet,

  /// The site asked for a pause (too many requests, robot check): goes on by itself later.
  waitingSite,
  paused,
  done,
  failed,
}

/// One row of the download list.
class DownloadJob {
  const DownloadJob({
    required this.id,
    required this.link,
    required this.title,
    required this.wish,
    required this.added,
    this.thumbnail,
    this.saveIn,
    this.folder,
    this.number,
    this.formats,
    this.status = JobStatus.queued,
    this.progress,
    this.file,
    this.failure,
    this.note,
    this.sitePauses = 0,
  });

  final String id;
  final FoundLink link;
  final String title;
  final Wish wish;
  final DateTime added;
  final String? thumbnail;

  /// The folder chosen for this download; null = the one in Settings.
  final String? saveIn;

  /// A playlist's own folder, and the number put before the name ("01").
  final String? folder;
  final String? number;

  /// The files chosen the first time: after a break the same ones go on.
  final String? formats;
  final JobStatus status;
  final DownloadProgress? progress;
  final File? file;
  final FailureKind? failure;

  /// Something worth telling ("Saved without subtitles").
  final String? note;

  /// How often the site asked for a pause.
  final int sitePauses;

  bool get running => status == JobStatus.running || status == JobStatus.waitingInternet;
  bool get active => running || status == JobStatus.queued || status == JobStatus.waitingSite;

  DownloadJob copyWith({
    String? title,
    String? thumbnail,
    String? formats,
    JobStatus? status,
    DownloadProgress? Function()? progress,
    File? file,
    FailureKind? Function()? failure,
    String? note,
    int? sitePauses,
  }) => DownloadJob(
    id: id,
    link: link,
    title: title ?? this.title,
    wish: wish,
    added: added,
    thumbnail: thumbnail ?? this.thumbnail,
    saveIn: saveIn,
    folder: folder,
    number: number,
    formats: formats ?? this.formats,
    status: status ?? this.status,
    progress: progress == null ? this.progress : progress(),
    file: file ?? this.file,
    failure: failure == null ? this.failure : failure(),
    note: note ?? this.note,
    sitePauses: sitePauses ?? this.sitePauses,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'url': link.url,
    'title': title,
    'wish': wish.toJson(),
    'added': added.toIso8601String(),
    'thumbnail': thumbnail,
    'saveIn': saveIn,
    'folder': folder,
    'number': number,
    'formats': formats,
    'fraction': progress?.fraction,
  };

  /// A row from the last time the app was open: paused. Null when it can't be read.
  static DownloadJob? fromJson(Map<String, Object?> j) {
    final link = readLink('${j['url']}');
    final id = '${j['id']}';
    if (link == null || !RegExp(r'^dl-[0-9-]+$').hasMatch(id)) return null;
    return DownloadJob(
      id: id,
      link: link,
      title: '${j['title']}',
      wish: Wish.fromJson((j['wish']! as Map).cast()),
      added: DateTime.parse('${j['added']}'),
      thumbnail: j['thumbnail'] as String?,
      saveIn: j['saveIn'] as String?,
      folder: j['folder'] as String?,
      number: j['number'] as String?,
      formats: j['formats'] as String?,
      status: JobStatus.paused,
      progress: DownloadProgress(fraction: (j['fraction'] as num?)?.toDouble()),
    );
  }
}

/// The unfinished downloads, kept in the app's own folder so they are still there after closing or a power cut.
class JobStore {
  const JobStore(this.file);

  final File file;
  static const Duration keepFor = Duration(days: 7);

  List<DownloadJob> load() {
    try {
      if (!file.existsSync()) return const [];
      final old = DateTime.now().subtract(keepFor);
      return [
        for (final j in jsonDecode(file.readAsStringSync()) as List)
          if (DownloadJob.fromJson((j as Map).cast()) case final DownloadJob job when job.added.isAfter(old)) job,
      ];
    } on Object {
      return const []; // a damaged list must never stop the app from opening
    }
  }

  /// Written beside the old list first, so a power cut can't leave half a list.
  void save(List<DownloadJob> jobs) {
    try {
      final open = [
        for (final j in jobs)
          if (j.status != JobStatus.done) j.toJson(),
      ];
      if (open.isEmpty) {
        if (file.existsSync()) file.deleteSync();
        return;
      }
      file.parent.createSync(recursive: true);
      File('${file.path}.new')
        ..writeAsStringSync(jsonEncode(open), flush: true)
        ..renameSync(file.path);
    } on FileSystemException {
      // Disk full or in use: the downloads themselves go on.
    }
  }
}
