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
- **YouTube soon asks "are you a bot?" / LOGIN_REQUIRED after many reads in a short time** (about 20 in an hour of testing).
  Test with one link at a time, use other sites for the general flow, and wait before trying again.
- **YouTube light route**: `--extractor-args youtube:player_client=visionos` needs no deno, answered in 5 s against 12 s and
  gave all sizes up to 4K (2026-12-30). The engine tries it first, then the normal way.
- **`$PWD` in Git Bash is `/c/…`; inside `deno:$PWD/…` it is not translated**, so yt-dlp silently runs without deno. Use
  `cygpath -m`. Check the `[debug] JS runtimes` line with `-v`.
- Git Bash treats `tools/yt-dlp` and `tools/yt-dlp.exe` as the same name in tests like `[ -d … ]`.
- YouTube lists sound without rates in some answers (ids 233, 234): the later one is better.
- Widget tests: no `pumpAndSettle` while a progress bar without a value is on screen (it never stops moving).
- "unable to download video data: timed out" is a dropped line, not a refusal: keep the same file (fixed in `failure.dart`;
  MICBOL Player's copy still has it).
- When testing speed, first check the line itself (a speed-test site, `ping -n 12 1.1.1.1`): Wi-Fi drops look like throttling.
- yt-dlp puts VP9 + AAC in an `.mkv` unless told `--merge-output-format mp4` (`SaveOption.mp4` decides).
- `CallbackShortcuts` stops working when nothing has the focus: for a key that must work everywhere use
  `HardwareKeyboard.instance.addHandler`.
- TikTok blocks some posts per connection ("Your IP address is blocked") while others work: try another post before
  looking for a bug. Vimeo refused every way from Michael's connection (2026-12-30).
- An automatic picture right after a tap shows half-finished animations (boxes looked filled): pump twice first.
- **Never use `yt-dlp -U` on the unpacked yt-dlp**: it puts the slower single file in its place (start about twice as long).
  Get `yt-dlp_win.zip` instead.
- **`.gitignore`: `tools/` hides every folder with that name, also `lib/core/tools/`.** The code on GitHub was incomplete from
  D1 until D3 (2026-12-30). A rule for the top folder needs a slash in front: `/tools/`. `test/repo_complete_test.dart`
  checks it. Look at `git status` after making new folders.
- Everything in the downloads controller that is not needed for the next download must not be waited for (`unawaited`): it
  keeps a place in the list busy.
- **Explorer needs quotes around every path**: `Process.start` leaves them out when there is no space, and then a comma cuts the
  name (`C:\Videos\a,b.mp4`: Play did nothing, Open folder went to the wrong place). `open_with_windows.dart` adds them itself.
- GitHub gave one download only 23 KB/s on a line that could do 176: eight parts at once (`curl -r from-to`) were several times
  faster. Check the SHA-256 after joining.
- Tests that wait a fixed few milliseconds fail on a busy PC: wait for the state itself (`becomes` in
  `downloads_controller_test.dart`), and give short states (a rest of 0.3 s) enough time to be seen.
- A test that fails only now and then: read its message before explaining it. "robot check" looked like bad timing, but the
  downloads controller used `ref` in a `finally` after it was closed. Keep what an ending job needs in a field, not behind `ref`.
- Never run `flutter test` several times at once in one project: they share `build/test_cache` and can hang.
- `bash tool/verify.sh | tail && git push` pushes also when a check failed (the result is that of `tail`): `set -o pipefail` first.
- Flutter leaves its own licence list out in tests: an empty list in a test picture is not a fault of the app.
- Inno Setup's remover runs as `_unins.tmp` (that is the process name in PowerShell); with `/VERYSILENT` alone it still asks its
  question, with `/SUPPRESSMSGBOXES` it takes "No" (settings stay).
- yt-dlp's `--concurrent-fragments` does nothing for normal YouTube files (`https`, one connection). `pieces.dart` rewrites its answer into
  2 MB pieces. Such a file must never share a name with one that came in one go: yt-dlp would add pieces to the old bytes (hence `-2m`).
- On a noisy line compare speeds in alternating rounds, with the real yt-dlp; single runs swing 3x here.
- A file with no codec named (`vcodec: null`) is not sound: TED's ready-made video was joined as the sound, and the result was silent. After
  a real download always check that the file has picture AND sound.
- YouTube can refuse only the subtitles (429, "your computer or network may be sending automated queries") while the video works. It goes by
  internet address; yt-dlp has no fix (issues 13831, 7123). Automatically translated ones are refused most.
