/// Keeps yt-dlp up to date. Not with yt-dlp's own `-U`: that puts the slower single-file program in place of the unpacked
/// one (docs/GOTCHAS.md). No Flutter imports.
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'github_release.dart';
import 'tools_runner.dart';

enum UpdateResult { updated, alreadyNewest, noInternet, failed }

/// Each version has its own folder in [folder], named by its number, and only gets that name after it was checked and
/// started once. So a folder with a version's name is always whole, whatever happened (power cut, no internet).
class YtDlpUpdater {
  YtDlpUpdater(this.tools, this.folder, {this.releases = ytDlpReleases, Future<String?> Function(String exe)? tryStart})
    : _tryStart = tryStart ?? _versionOf;

  final ToolPaths tools;
  final Directory folder;
  final String releases;
  final Future<String?> Function(String exe) _tryStart;
  Future<UpdateResult>? _running;

  static const String _zipName = 'yt-dlp_win.zip';
  static final RegExp _version = RegExp(r'^\d{4}\.\d{2}\.\d{2}(\.\d+)?$');

  /// At the start of the app: uses the newest version that is there, keeps one more, removes the rest.
  Future<void> prepare() async {
    try {
      if (!await folder.exists()) return;
      final shipped = await shippedVersion();
      final found = <String>[];
      await for (final item in folder.list(followLinks: false)) {
        final name = p.basename(item.path);
        if (item is Directory && _version.hasMatch(name) && (shipped == null || isNewer(name, shipped))) {
          found.add(name);
        } else if (name != _refusedName) {
          await _delete(item);
        }
      }
      found.sort((a, b) => isNewer(a, b) ? -1 : 1);
      for (final old in found.skip(2)) {
        await _delete(Directory(p.join(folder.path, old)));
      }
      tools.newer = [for (final v in found.take(2)) p.join(folder.path, v)];
    } on FileSystemException {
      // The yt-dlp that came with the app is used.
    }
  }

  /// tool/fetch_tools.sh writes it beside the program, so it need not be started for this.
  Future<String?> shippedVersion() async {
    try {
      final text = await File(p.join(p.dirname(tools.shippedYtDlp), 'version.txt')).readAsString();
      return text.trim();
    } on FileSystemException {
      return _tryStart(tools.shippedYtDlp);
    }
  }

  Future<String?> currentVersion() async {
    final exe = tools.ytDlp;
    return exe == tools.shippedYtDlp ? shippedVersion() : p.basename(p.dirname(exe));
  }

  /// Gets the newest yt-dlp when there is a newer one. Downloads that are running keep the old one. Never throws.
  Future<UpdateResult> update() => _running ??= _update().whenComplete(() => _running = null);

  static const String _refusedName = 'refused.txt';
  File get _refused => File(p.join(folder.path, _refusedName));

  Future<UpdateResult> _update() async {
    final zip = File(p.join(folder.path, 'new.zip'));
    final unpacked = Directory(p.join(folder.path, 'new'));
    try {
      final newest = await latestVersion(releases);
      if (newest == null || !_version.hasMatch(newest)) return UpdateResult.failed;
      final current = await currentVersion();
      if (current != null && !isNewer(newest, current)) return UpdateResult.alreadyNewest;
      final home = Directory(p.join(folder.path, newest));
      // Didn't work before, or was taken away (antivirus): not the same 24 MB again every day.
      if (await home.exists()) return UpdateResult.failed;
      if (await _refused.exists() && (await _refused.readAsString()).trim() == newest) return UpdateResult.failed;

      await folder.create(recursive: true);
      await _delete(unpacked);
      final files = '$releases/download/$newest';
      final sums = File(p.join(folder.path, 'sums.txt'));
      await _get('$files/SHA2-256SUMS', sums);
      final wanted = RegExp(
        '^([0-9a-f]{64}) [ *]${RegExp.escape(_zipName)}\\s*\$',
        multiLine: true,
      ).firstMatch(await sums.readAsString())?.group(1);
      await _delete(sums);
      if (wanted == null) return UpdateResult.failed;
      await _get('$files/$_zipName', zip);
      // A damaged download may work tomorrow: it is not remembered as refused.
      if (await sha256Of(zip) != wanted) return UpdateResult.failed;

      await unpacked.create();
      final tar = await Process.run(_system('tar.exe'), ['-xf', zip.path, '-C', unpacked.path]);
      if (tar.exitCode != 0 || await _tryStart(p.join(unpacked.path, 'yt-dlp.exe')) != newest) {
        await _refused.writeAsString(newest);
        return UpdateResult.failed;
      }
      await _rename(unpacked, home.path);
      tools.newer = [home.path, ...tools.newer];
      return UpdateResult.updated;
    } on FileSystemException {
      return UpdateResult.failed;
    } on ProcessException {
      return UpdateResult.failed;
    } on IOException {
      return UpdateResult.noInternet;
    } on TimeoutException {
      return UpdateResult.noInternet;
    } finally {
      await _delete(zip);
      await _delete(unpacked);
    }
  }

  static Future<void> _get(String url, File to) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final answer = await (await client.getUrl(Uri.parse(url))).close().timeout(const Duration(seconds: 30));
      if (answer.statusCode != 200) throw HttpException('${answer.statusCode}');
      final out = to.openWrite();
      try {
        await out.addStream(answer.timeout(const Duration(seconds: 60)));
      } finally {
        await out.close();
      }
    } finally {
      client.close(force: true);
    }
  }

  /// Windows (an antivirus looking at the new files) may hold the folder for a moment.
  static Future<void> _rename(Directory from, String to) async {
    for (var i = 0; ; i++) {
      try {
        await from.rename(to);
        return;
      } on FileSystemException {
        if (i == 10) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  /// Only for things inside [folder]. What can't be deleted now goes at the next start.
  Future<void> _delete(FileSystemEntity item) async {
    if (!p.isWithin(folder.path, item.path)) return;
    try {
      if (await item.exists()) await item.delete(recursive: true);
    } on FileSystemException {
      // in use
    }
  }

  static Future<String?> _versionOf(String exe) async {
    try {
      final process = await Process.start(exe, ['--ignore-config', '--version']);
      final out = process.stdout.transform(systemEncoding.decoder).join();
      unawaited(process.stderr.drain<void>());
      final code = await process.exitCode.timeout(
        const Duration(minutes: 2),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      return code == 0 ? (await out).trim() : null;
    } on ProcessException {
      return null;
    }
  }
}

String _system(String program) => p.join(Platform.environment['SystemRoot'] ?? r'C:\Windows', 'System32', program);

/// The SHA-256 of [file] by Windows' own certutil; null when it can't be read.
Future<String?> sha256Of(File file) async {
  final result = await Process.run(_system('certutil.exe'), ['-hashfile', file.path, 'SHA256']);
  if (result.exitCode != 0) return null;
  return RegExp(r'^[0-9a-f]{64}\s*$', multiLine: true).firstMatch('${result.stdout}')?.group(0)?.trim();
}
