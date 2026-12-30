import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/tools/github_release.dart';
import 'package:micbol_downloader/core/tools/tools_runner.dart';
import 'package:micbol_downloader/core/tools/ytdlp_update.dart';
import 'package:path/path.dart' as p;

/// A pretend GitHub on this computer, with a real zip; only "starting" the program is pretended.
void main() {
  late Directory dir;
  late HttpServer server;
  late int port;
  late ToolPaths tools;
  late String zipSum;
  late List<int> zipBytes;
  var newest = '2026.12.12';
  var starts = true;
  final asked = <String>[];

  Directory updates() => Directory(p.join(dir.path, 'updates'));
  YtDlpUpdater updater() => YtDlpUpdater(
    tools,
    updates(),
    releases: 'http://127.0.0.1:$port/releases',
    tryStart: (exe) async => starts && File(exe).existsSync() ? File(exe).readAsString() : null,
  );

  setUp(() async {
    newest = '2026.12.12';
    starts = true;
    asked.clear();
    dir = await Directory.systemTemp.createTemp('micbol_update');
    tools = ToolPaths(p.join(dir.path, 'tools'));
    final shipped = Directory(p.dirname(tools.shippedYtDlp))..createSync(recursive: true);
    File(tools.shippedYtDlp).writeAsStringSync('2026.12.06');
    File(p.join(shipped.path, 'version.txt')).writeAsStringSync('2026.12.06\n');
    final inside = Directory(p.join(dir.path, 'inside', '_internal'))..createSync(recursive: true);
    File(p.join(inside.parent.path, 'yt-dlp.exe')).writeAsStringSync('2026.12.12');
    File(p.join(inside.path, 'x.dll')).writeAsStringSync('x');
    final zip = File(p.join(dir.path, 'a.zip'));
    final made = await Process.run(p.join(Platform.environment['SystemRoot']!, 'System32', 'tar.exe'), [
      '-a',
      '-cf',
      zip.path,
      '-C',
      inside.parent.path,
      '.',
    ]);
    expect(made.exitCode, 0);
    zipBytes = zip.readAsBytesSync();
    zipSum = (await sha256Of(zip))!;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    server.listen((request) async {
      final path = request.uri.path;
      asked.add(p.url.basename(path));
      final answer = request.response;
      if (path.endsWith('/latest')) {
        answer.statusCode = 302;
        answer.headers.set('location', newest.isEmpty ? '/releases' : 'https://x/releases/tag/$newest');
      } else if (path.endsWith('/SHA2-256SUMS')) {
        answer.write('${'0' * 64}  yt-dlp.exe\n$zipSum  yt-dlp_win.zip\n${'1' * 64}  yt-dlp_win_x86.zip\n');
      } else {
        answer.add(zipBytes);
      }
      await answer.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('gets, checks, unpacks and uses the newest; finds it again at the next start', () async {
    expect(await updater().update(), UpdateResult.updated);
    expect(tools.ytDlp, p.join(updates().path, '2026.12.12', 'yt-dlp.exe'));
    expect(File(p.join(updates().path, '2026.12.12', '_internal', 'x.dll')).existsSync(), isTrue);
    expect([for (final f in updates().listSync()) p.basename(f.path)], ['2026.12.12']);
    expect(await updater().update(), UpdateResult.alreadyNewest);

    tools.newer = const [];
    final next = updater();
    await next.prepare();
    expect(await next.currentVersion(), '2026.12.12');
  });

  test('a damaged file is refused and nothing changes; a good one works later', () async {
    final good = zipSum;
    zipSum = 'a' * 64;
    expect(await updater().update(), UpdateResult.failed);
    expect(tools.ytDlp, tools.shippedYtDlp);
    expect(updates().listSync(), isEmpty);
    zipSum = good;
    expect(await updater().update(), UpdateResult.updated);
  });

  test('one that does not start is not used, and not fetched again every day', () async {
    starts = false;
    expect(await updater().update(), UpdateResult.failed);
    expect(tools.ytDlp, tools.shippedYtDlp);
    asked.clear();
    starts = true;
    await updater().prepare();
    expect(await updater().update(), UpdateResult.failed);
    expect(asked, ['latest']);
  });

  test('taken away afterwards (antivirus): the one that came with the app is used', () async {
    await updater().update();
    File(tools.ytDlp).deleteSync();
    expect(tools.ytDlp, tools.shippedYtDlp);
    asked.clear();
    expect(await updater().update(), UpdateResult.failed);
    expect(asked, ['latest']);
  });

  test('keeps two newer versions, removes older ones and half-finished work', () async {
    for (final v in ['2026.12.10', '2026.12.09', '2026.12.11', '2026.11.01', 'new']) {
      Directory(p.join(updates().path, v)).createSync(recursive: true);
      File(p.join(updates().path, v, 'yt-dlp.exe')).writeAsStringSync(v);
    }
    await updater().prepare();
    expect({for (final f in updates().listSync()) p.basename(f.path)}, {'2026.12.11', '2026.12.10'});
    expect(await updater().currentVersion(), '2026.12.11');
  });

  test('no internet, or no release yet', () async {
    newest = '';
    expect(await latestVersion('http://127.0.0.1:$port/releases'), isNull);
    expect(await updater().update(), UpdateResult.failed);
    await server.close(force: true);
    expect(await updater().update(), UpdateResult.noInternet);
  });

  test('two asks at once share one update', () async {
    final one = updater();
    expect(await Future.wait([one.update(), one.update()]), [UpdateResult.updated, UpdateResult.updated]);
    expect(asked.where((a) => a.endsWith('.zip')), hasLength(1));
  });

  test('a newer yt-dlp that Windows refuses to start: the shipped one is tried', () async {
    await updater().update(); // its "program" is only text
    final runner = ToolsRunner(tools, cacheFolder: dir.path);
    await expectLater(runner.run(['--version'], cancel: CancelToken()), throwsA(isA<ProcessException>()));
    expect(tools.newer, isEmpty);
  });

  test('comparing versions', () {
    expect(isNewer('2026.12.12', '2026.12.06'), isTrue);
    expect(isNewer('2026.12.12.1', '2026.12.12'), isTrue);
    expect(isNewer('0.10.0', '0.9.9'), isTrue);
    expect(isNewer('0.1.0', '0.1.0'), isFalse);
    expect(isNewer('0.1', '0.1.0'), isFalse);
  });
}
