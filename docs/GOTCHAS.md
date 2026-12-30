# GOTCHAS — expected errors and their fixes (add every new lesson the same day)

## Carried over from MICBOL Player (same PC, same tools)
- **Git Bash heredocs turn a double backslash into a single one** — write scripts and Dart files with the Write tool, not heredocs.
- **`rm -rf`-style commands are blocked/dangerous on Windows** — use safe, specific deletes.
- **Line endings**: files may use CRLF — keep each file's existing endings (git warns "LF will be replaced by CRLF").
- **`Isolate.run` inside an instance method can fail** ("Illegal argument in isolate message"): the closure may carry
  the object along. Put `Isolate.run(() => …)` in a top-level function that gets only plain values.
- **Windows ships its own older copies of some DLLs** (e.g. onnxruntime 1.17 in System32) that are found before the
  ones next to your program. If a bundled DLL "is not the right version", load it by full path first or put it next to
  the .exe. Ship tools in the app folder and call them by **absolute path**, never by name from PATH.
- **Riverpod 3**: don't use `ref` after `await` without checking `ref.mounted`; never in `dispose()` of a widget —
  read what you need earlier (e.g. `late final x = ref.read(...)`).
- **Widget tests**: real file I/O in `testWidgets` may never finish under the fake clock — use sync I/O for small files
  or `tester.runAsync`; a `periodic` timer makes `pumpAndSettle` time out — use `pump(Duration)`.

## Windows desktop (expected)
- yt-dlp prints progress with `\r` unless `--newline` is given — always pass `--newline`.
- Killing yt-dlp does not kill the ffmpeg it started: use `taskkill /T /F /PID <pid>`.
- **BtbN ffmpeg daily builds are deleted after about two weeks**; month-end builds stay. Pin a month-end build. The repo
  moved to `FFmpeg-Builds/FFmpeg-Builds` (old links redirect; use `curl -L`).
- On Windows yt-dlp finds `deno.exe` by itself when it is in the same folder; from elsewhere: `--js-runtimes deno:<path>`.
- Claude Code cannot push `main` (deny rule in `.claude/settings.json`): Michael runs the very first push.
- The first `flutter test` and Windows build are slow (several minutes in total); later ones are faster.
- **Git Bash's `unzip` does not match `*` across folders** (`*ffmpeg.exe` misses `…/bin/ffmpeg.exe`): find the full name
  with `unzip -Z1` first.
