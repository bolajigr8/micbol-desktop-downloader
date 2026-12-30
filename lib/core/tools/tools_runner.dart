/// Starts yt-dlp and reads what it says. No shell: arguments always go as a list. No Flutter imports.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'windows_job.dart';

/// Where the helper programs are.
class ToolPaths {
  ToolPaths(this.folder);

  final String folder;

  /// Folders of newer yt-dlps the app got by itself, best first (see ytdlp_update.dart).
  List<String> newer = const [];

  /// The yt-dlp that came with the app.
  String get shippedYtDlp => p.join(folder, 'yt-dlp', 'yt-dlp.exe');

  /// The newest one that is really there (an antivirus may have taken it away).
  String get ytDlp =>
      newer.map((f) => p.join(f, 'yt-dlp.exe')).firstWhere((f) => File(f).existsSync(), orElse: () => shippedYtDlp);
  String get deno => p.join(folder, 'deno.exe');

  bool get complete =>
      [ytDlp, deno, p.join(folder, 'ffmpeg.exe'), p.join(folder, 'ffprobe.exe')].every((f) => File(f).existsSync());

  /// The "tools" folder next to the app; while developing, the one in the project.
  static ToolPaths find({String? programPath}) {
    final program = programPath ?? Platform.resolvedExecutable;
    final beside = p.join(p.dirname(program), 'tools');
    final build = program.replaceAll('/', r'\').indexOf(r'\build\windows\');
    if (build > 0 && !Directory(beside).existsSync()) return ToolPaths(p.join(program.substring(0, build), 'tools'));
    return ToolPaths(beside);
  }
}

class CancelToken {
  bool _cancelled = false;
  bool _keep = false;
  final Completer<void> _done = Completer<void>();

  bool get cancelled => _cancelled;
  Future<void> get whenCancelled => _done.future;

  /// Stopped for a while (pause, closing the app): what was downloaded stays.
  bool get keep => _keep;

  void cancel({bool keep = false}) {
    if (_cancelled) return;
    _keep = keep;
    _cancelled = true;
    _done.complete();
  }
}

class RunResult {
  const RunResult(this.code, this.out, this.errors);

  final int code;
  final String out;
  final String errors;
}

class ToolsRunner {
  const ToolsRunner(this.tools, {required this.cacheFolder});

  final ToolPaths tools;
  final String cacheFolder;

  /// Runs yt-dlp with [args]. With [onLine] each line is handed over; otherwise the whole output is in the result.
  Future<RunResult> run(List<String> args, {required CancelToken cancel, void Function(String line)? onLine}) async {
    if (cancel.cancelled) return const RunResult(-1, '', '');
    final process = await _start([
      '--ignore-config',
      '--encoding',
      'utf-8',
      '--cache-dir',
      cacheFolder,
      '--ffmpeg-location',
      tools.folder,
      '--js-runtimes',
      'deno:${tools.deno}',
      ...args,
    ]);
    endWithApp(process.pid);
    unawaited(process.stdin.close().catchError((Object _) {}));
    var running = true;
    unawaited(
      cancel.whenCancelled.then((_) async {
        if (running) await _killTree(process.pid);
      }),
    );
    const decoder = Utf8Decoder(allowMalformed: true);
    final out = StringBuffer();
    final errors = <String>[];
    final reading = Future.wait([
      if (onLine == null)
        process.stdout.transform(decoder).forEach(out.write)
      else
        process.stdout.transform(decoder).transform(const LineSplitter()).forEach(onLine),
      process.stderr.transform(decoder).transform(const LineSplitter()).forEach((line) {
        onLine?.call(line);
        errors.add(line);
        if (errors.length > 200) errors.removeAt(0);
      }),
    ]);
    final code = await process.exitCode;
    running = false;
    await reading;
    return RunResult(code, out.toString(), errors.join('\n'));
  }

  /// A newer yt-dlp that can't be started is left out from then on, and the one before is used.
  Future<Process> _start(List<String> args) async {
    while (true) {
      final program = tools.ytDlp;
      try {
        return await Process.start(program, args, runInShell: false);
      } on ProcessException {
        if (program == tools.shippedYtDlp) rethrow;
        tools.newer = [
          for (final f in tools.newer)
            if (f != p.dirname(program)) f,
        ];
      }
    }
  }

  /// Stops yt-dlp and the ffmpeg / deno it started.
  static Future<void> _killTree(int pid) async {
    final windows = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    await Process.run(p.join(windows, 'System32', 'taskkill.exe'), ['/T', '/F', '/PID', '$pid']);
  }
}
