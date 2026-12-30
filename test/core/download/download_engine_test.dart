import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/download_engine.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:path/path.dart' as p;

const answer =
    '{"title": "My: video", "duration": 60, "formats": [{"format_id": "18", "height": 360, "vcodec": "avc1", '
    '"acodec": "mp4a", "protocol": "https", "filesize": 1000}]}';
const bigAnswer =
    '{"title": "Big", "duration": 60, "formats": [{"format_id": "18", "height": 360, "vcodec": "avc1", '
    '"acodec": "mp4a", "protocol": "https", "filesize": 9000000, "url": "https://r1.googlevideo.com/v?a=1"}]}';
const refused = 'ERROR: [youtube] a: Sign in to confirm you’re not a bot';
const dropped = 'ERROR: unable to download video data: timed out';

/// Answers each run with the next planned error, or success when the plan is empty.
class FakeRunner implements ToolsRunner {
  final List<String> plan = [];
  final List<List<String>> runs = [];
  String says = answer;

  /// Runs that stop by themselves only when told to (a pause).
  bool hang = false;

  @override
  Future<RunResult> run(List<String> args, {required CancelToken cancel, void Function(String line)? onLine}) async {
    runs.add(args);
    if (hang && onLine != null) {
      onLine('MBPROGRESS|18|downloading|500|1000|NA|100');
      await File(p.join(args[args.indexOf('-P') + 1].substring(5), 'a.part')).writeAsString('half');
      await cancel.whenCancelled;
      return const RunResult(1, '', '');
    }
    if (plan.isNotEmpty) return RunResult(1, '', plan.removeAt(0));
    if (onLine == null) return RunResult(0, says, '');
    final folder = args[args.indexOf('-P') + 1].substring('home:'.length);
    final file = await File(p.join(folder, 'x [a].mp4')).writeAsString('video');
    onLine('MBPROGRESS|18|downloading|500|1000|NA|100');
    onLine('MBFILE|${file.path}');
    return const RunResult(0, '', '');
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late FakeRunner runner;
  late DownloadEngine engine;

  /// Answers to "is the site out of reach?", one for each question; empty = it can be reached.
  final offline = <bool>[];
  final link = readLink('https://youtu.be/a')!;

  setUp(() async {
    offline.clear();
    dir = await Directory.systemTemp.createTemp('micbol_engine');
    final tools = ToolPaths(p.join(dir.path, 'tools'));
    for (final f in ['yt-dlp/yt-dlp.exe', 'deno.exe', 'ffmpeg.exe', 'ffprobe.exe']) {
      await File(p.join(tools.folder, f)).create(recursive: true);
    }
    engine = DownloadEngine(
      tools: tools,
      workFolder: Directory(p.join(dir.path, 'work')),
      runner: runner = FakeRunner(),
      online: (_) async => offline.isEmpty || !offline.removeAt(0),
    );
  });
  tearDown(() => dir.delete(recursive: true));

  final waiting = <bool>[];

  Future<File> save(Reading reading, {CancelToken? cancel, SaveOption? option}) async {
    waiting.clear();
    final saved = await engine.download(
      reading,
      option ?? saveOptions(reading.info, playsEverywhere: false).first,
      Directory(p.join(dir.path, 'saved')),
      id: 'dl-1',
      cancel: cancel ?? CancelToken(),
      onProgress: (_) {},
      onWaiting: waiting.add,
    );
    return saved.file;
  }

  List<FileSystemEntity> leftovers() => engine.workFolder.listSync();

  test('saves with the answer already read, under the video title, and leaves nothing behind', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    final file = await save(reading);
    expect(p.basename(file.path), 'My video.mp4');
    expect(await file.readAsString(), 'video');
    expect(runner.runs, hasLength(2));
    expect(runner.runs.last, contains('--load-info-json'));
    await engine.forget(reading);
    expect(leftovers(), isEmpty);
  });

  test('YouTube refuses the light way once: the full way is tried', () async {
    runner.plan.add(refused);
    await engine.read(link, cancel: CancelToken());
    expect(runner.runs, hasLength(2));
    expect(runner.runs.first.join(' '), contains('visionos'));
    expect(runner.runs.last.join(' '), isNot(contains('visionos')));
  });

  test('a private video is told at once', () async {
    runner.plan.add('ERROR: Private video');
    await expectLater(
      engine.read(link, cancel: CancelToken()),
      throwsA(isA<DownloadFailure>().having((e) => e.kind, 'kind', FailureKind.private)),
    );
    expect(runner.runs, hasLength(1));
  });

  test('the line drops: goes on with the same answer and file', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    runner.plan.add('ERROR: timed out');
    await save(reading);
    expect(runner.runs, hasLength(3));
    expect(runner.runs[2], contains('--load-info-json'));
    expect(runner.runs[2][runner.runs[2].indexOf('-P') + 1], runner.runs[1][runner.runs[1].indexOf('-P') + 1]);
  });

  test('old addresses are refused (403): the link is read again', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    runner.plan.add('ERROR: unable to download video data: HTTP Error 403: Forbidden');
    await save(reading);
    expect(runner.runs.last, isNot(contains('--load-info-json')));
  });

  test('a time-out while the video comes in is the line, not a refusal', () {
    expect(classifyFailure('failed', dropped), FailureKind.network);
    expect(
      classifyFailure('failed', 'ERROR: unable to download video data: HTTP Error 403: Forbidden'),
      FailureKind.forbidden,
    );
  });

  test('a big YouTube file comes in pieces; refused addresses are read again and the same file goes on', () async {
    runner.says = bigAnswer;
    final reading = await engine.read(link, cancel: CancelToken());
    runner.plan.add('ERROR: unable to download video data: HTTP Error 403: Forbidden');
    await save(reading);
    String name(List<String> run) => run.lastWhere((a) => a.startsWith('%(id)'));
    expect(runner.runs, hasLength(4)); // read, refused, read again, saved
    expect(runner.runs[1].join(' '), contains('pieces.json'));
    expect(runner.runs[2], contains('-J'));
    expect(runner.runs[3].join(' '), contains('pieces.json'));
    expect(name(runner.runs[1]), contains('-2m.'));
    expect(name(runner.runs[3]), name(runner.runs[1]));
    await engine.forget(reading);
    expect(leftovers(), isEmpty);
  });

  test('refused again with nothing new: the usual way, in one go', () async {
    runner.says = bigAnswer;
    final reading = await engine.read(link, cancel: CancelToken());
    const no = 'ERROR: unable to download video data: HTTP Error 403: Forbidden';
    runner.plan.addAll([no, refused, refused, refused, refused, refused, refused, refused]);
    expect((await save(reading)).existsSync(), isTrue);
    expect(runner.runs.last.join(' '), isNot(contains('pieces.json')));
  });

  test('Cancel removes the unfinished download', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    final cancel = CancelToken()..cancel();
    await expectLater(
      save(reading, cancel: cancel),
      throwsA(isA<DownloadFailure>().having((e) => e.kind, 'kind', FailureKind.cancelled)),
    );
    expect(leftovers(), hasLength(1)); // only the answer, for another choice
  });

  test('no internet: waits as long as needed, then goes on with the same file', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    // Without internet the message can be about anything.
    runner.plan.add('ERROR: ffmpeg exited with code 1');
    offline.addAll([true, true, true, false]);
    await save(reading);
    expect(waiting, [true, false]);
    expect(runner.runs, hasLength(3));
    expect(runner.runs[2], contains('--load-info-json'));
    expect(offline, isEmpty);
  });

  test('Pause keeps the unfinished part, and the same id finds it again', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    runner.hang = true;
    final cancel = CancelToken();
    final saving = save(reading, cancel: cancel);
    final ended = expectLater(saving, throwsA(isA<DownloadFailure>()));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    cancel.cancel(keep: true);
    await ended;
    final part = File(p.join(engine.workFolder.path, 'dl-1', 'a.part'));
    expect(part.existsSync(), isTrue);
    await engine.cleanOldWork({'dl-1'});
    expect(part.existsSync(), isTrue);
    runner.hang = false;
    await save(reading);
    expect(part.existsSync(), isFalse);
  });

  test('subtitles that fail never stop the video', () async {
    final reading = await engine.read(link, cancel: CancelToken());
    runner.plan.add("ERROR: Unable to download video subtitles for 'en': HTTP Error 429: Too Many Requests");
    final base = saveOptions(reading.info, playsEverywhere: false).first;
    final saved = await engine.download(
      reading,
      SaveOption(
        label: base.label,
        formats: base.formats,
        choice: base.choice.copyWith(subtitles: Subtitles.auto, subtitleLangs: 'en'),
      ),
      Directory(p.join(dir.path, 'saved')),
      id: 'dl-1',
      cancel: CancelToken(),
      onProgress: (_) {},
    );
    expect(saved.withoutSubtitles, isTrue);
    expect(runner.runs[1], contains('--embed-subs'));
    expect(runner.runs[2], isNot(contains('--embed-subs')));
    expect(runner.runs[2], contains('--load-info-json'));
  });
}
