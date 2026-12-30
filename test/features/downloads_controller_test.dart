import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/progress.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/download/wish.dart';
import 'package:micbol_downloader/features/downloads/downloads_controller.dart';
import 'package:micbol_downloader/features/downloads/job.dart';
import 'package:path/path.dart' as p;

import 'fake_engine.dart';

MediaInfo videoCalled(String title, {String format = '18'}) => MediaInfo.fromJson({
  'title': title,
  'duration': 60,
  'formats': [
    {'format_id': format, 'height': 360, 'vcodec': 'avc1', 'acodec': 'mp4a', 'protocol': 'https', 'filesize': 1000},
  ],
});

NewJob job(String name, {String site = 'https://youtu.be/', String? folder, String? number}) => NewJob(
  link: readLink('$site$name')!,
  title: name,
  wish: const Wish(kind: SaveKind.video, size: 720),
  folder: folder,
  number: number,
);

void main() {
  late Directory dir;
  late FakeEngine engine;
  late ProviderContainer app;

  ProviderContainer open({Duration siteRest = const Duration(milliseconds: 300)}) => ProviderContainer(
    overrides: [
      workFolderProvider.overrideWithValue(dir),
      engineProvider.overrideWithValue(engine),
      saveFolderProvider.overrideWith((ref) => Directory(r'C:\Saved')),
      sitePausesProvider.overrideWithValue([siteRest, siteRest]),
    ],
  );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('micbol_list');
    engine = FakeEngine((link, {required wholeList}) => videoCalled(link.url.split('/').last));
    app = open();
  });
  tearDown(() {
    app.dispose();
    dir.deleteSync(recursive: true);
  });

  List<DownloadJob> jobs() => app.read(downloadsProvider);
  DownloadsController list() => app.read(downloadsProvider.notifier);
  Map<String, JobStatus> status() => {for (final j in jobs()) j.title: j.status};
  Future<void> settle([int ms = 30]) => Future<void>.delayed(Duration(milliseconds: ms));

  test('two at a time; the next link is read early and starts when one ends', () async {
    list().add([job('a'), job('b'), job('c'), job('d')]);
    await settle();
    expect(engine.saves.map((s) => s.reading.info.title), ['a', 'b']);
    expect(engine.reads.length, 3);
    engine.saveOf('a').finish();
    await settle();
    expect(status(), {'a': JobStatus.done, 'b': JobStatus.running, 'c': JobStatus.running, 'd': JobStatus.queued});
    expect(engine.reads.where((r) => r.endsWith('/c')), hasLength(1));
  });

  test('cancel one: only that one goes, its part is deleted, the next starts', () async {
    list().add([job('a'), job('b'), job('c')]);
    await settle();
    final id = jobs().first.id;
    list().cancel(id);
    await settle();
    expect(status(), {'b': JobStatus.running, 'c': JobStatus.running});
    expect(engine.discarded, [id]);
  });

  test('Pause keeps the part; Continue goes on, also when pressed at once', () async {
    list().add([job('a')]);
    await settle();
    list().pause(jobs().first.id);
    await settle();
    expect(status(), {'a': JobStatus.paused});
    expect(engine.discarded, isEmpty);
    list().resume(jobs().first.id);
    await settle();
    expect(status(), {'a': JobStatus.running});
    list().pause(jobs().first.id);
    list().resume(jobs().first.id);
    await settle();
    expect(status(), {'a': JobStatus.running});
    expect(engine.saves, hasLength(3));
    expect(engine.saves.map((s) => s.id).toSet(), hasLength(1));
  });

  test('no internet while saving or reading: waits, then goes on by itself', () async {
    list().add([job('a')]);
    await settle();
    engine.saveOf('a').onWaiting!(true);
    expect(status(), {'a': JobStatus.waitingInternet});
    engine.saveOf('a').onWaiting!(false);
    expect(status(), {'a': JobStatus.running});

    engine.readFails = FailureKind.network;
    list().add([job('b')]);
    await settle();
    expect(status()['b'], JobStatus.waitingInternet);
    engine.readFails = null;
    engine.site!.complete();
    await settle(2300);
    expect(engine.saveOf('b').id, jobs().last.id);
  });

  test('closing and opening again: unfinished ones are paused, with the same id and files', () async {
    list().add([job('a'), job('b'), job('c', folder: 'My list', number: '03')]);
    await settle();
    engine.saveOf('a').finish();
    await settle();
    engine.saveOf('b').onProgress(const DownloadProgress(fraction: 0.5, bytes: 500, totalBytes: 1000));
    final before = {for (final j in jobs()) j.title: j.id};
    await list().stopForExit();
    app.dispose();

    engine.saves.clear();
    app = open();
    expect(status(), {'b': JobStatus.paused, 'c': JobStatus.paused});
    expect(jobs().first.progress!.fraction, 0.5);
    list().resumeAll();
    await settle();
    expect(engine.saveOf('b').id, before['b']);
    expect(engine.saveOf('c').start, '03 ');
    expect(p.basename(engine.saveOf('c').folder.path), 'My list');
    expect(engine.discarded, isEmpty);
    engine.saveOf('b').finish();
    engine.saveOf('c').finish();
    await settle();
    expect(File(p.join(dir.path, 'downloads.json')).existsSync(), isFalse);
  });

  test('the site changed the file: starts again and says so', () async {
    list().add([job('a')]);
    await settle();
    list().pause(jobs().first.id);
    await settle();
    engine.answer = (link, {required wholeList}) => videoCalled('a', format: '22');
    list().resume(jobs().first.id);
    await settle();
    expect(engine.discarded, [jobs().first.id]);
    expect(jobs().first.note, contains('started again'));
  });

  /// Waits until a row has [wanted]; a busy PC may need longer than usual.
  Future<void> becomes(String title, JobStatus wanted) async {
    for (var i = 0; i < 500 && status()[title] != wanted; i++) {
      await settle(10);
    }
    expect(status()[title], wanted);
  }

  test('a robot check: the whole site rests, other sites go on, then it continues', () async {
    // Long enough that a busy PC sees the rest before it is over.
    app.dispose();
    app = open(siteRest: const Duration(seconds: 2));
    list().add([job('a'), job('b'), job('v', site: 'https://vimeo.com/')]);
    await settle();
    engine.saveOf('a').fail(FailureKind.botCheck);
    await settle();
    expect(status(), {'a': JobStatus.waitingSite, 'b': JobStatus.running, 'v': JobStatus.running});
    list().add([job('c')]);
    engine.saveOf('v').finish();
    await becomes('c', JobStatus.waitingSite);
    await becomes('a', JobStatus.running);
  });

  test('closed just when a download starts: no error, and what was read is thrown away', () async {
    list().add([job('a')]);
    app.dispose();
    await settle();
    expect(engine.forgotten, 1);
  });

  test('a final problem fails only that row, and Try again works', () async {
    list().add([job('a')]);
    await settle();
    engine.saveOf('a').fail(FailureKind.private);
    await settle();
    expect(jobs().first.failure, FailureKind.private);
    list().resume(jobs().first.id);
    await settle();
    expect(status(), {'a': JobStatus.running});
  });

  test('a damaged list never stops the app; old and strange rows are left out', () {
    final file = File(p.join(dir.path, 'x.json'));
    for (final text in ['{', '[{"id":"../../x","url":"https://youtu.be/a"}]', '[{}]']) {
      file.writeAsStringSync(text);
      expect(JobStore(file).load(), isEmpty);
    }
    final old = DownloadJob(
      id: 'dl-1-1',
      link: readLink('https://youtu.be/a')!,
      title: 'old',
      wish: const Wish(kind: SaveKind.video),
      added: DateTime.now().subtract(const Duration(days: 8)),
    );
    JobStore(file).save([old]);
    expect(file.existsSync(), isTrue);
    expect(JobStore(file).load(), isEmpty);
  });
}
