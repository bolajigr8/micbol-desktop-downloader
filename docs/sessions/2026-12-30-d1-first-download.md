# 2026-12-30 — D1 first download

## Asked
Michael: proceed (D0 merged, repo now public); "make the app fast in downloading with selecting the options we want".

## Measured on Michael's PC (another build was using 100% of the processor, so times are rough)
- yt-dlp start: single .exe 9.6 / 5.5 / 4.5 s; unpacked `yt-dlp_win.zip` 3.7 / 2.0 / 1.7 s.
- Reading a YouTube link: .exe 13.3 s; unpacked 8.2 s (one run each). **Correction:** the deno path was wrong in these
  runs, so both were without deno. With deno 11.6 s, light route (visionos) 4.8 s, one run each.
- Streams (YouTube 1080p, 3 rounds, average): 1 stream 1.51, 3 streams 1.57, 6 streams 1.71 MB/s. Rounds vary from 1.1 to
  2.0, so no clear gain: the connection is the limit. (`--extractor-args youtube:formats=dashy` allows streams.)
- Same video at 1080p, picture only: H.264 282 MB, AV1 135 MB. At 720p: 159 against 69 MB.
- `--load-info-json` works: the link need not be read twice.

## Plan (waits for Michael's approval)
1. Tools: use the unpacked yt-dlp (SHA-256 pinned) in `tools/`.
2. `lib/core/download/tools_runner.dart`: start by full path, arguments as a list, progress, cancel (taskkill /T /F), errors.
3. Read the link as soon as it is pasted; keep the answer and give it to the download (`--load-info-json`).
4. Choices with sizes; "Fast" (smallest file at the same picture size) or "Plays everywhere" (H.264).
5. Work folder, then move to Downloads/MICBOL Downloader; never overwrite (add " (2)"); safe Windows names.
6. Progress, speed, time left, cancel, Open folder, Play; kind errors.
7. Tests, then real downloads: MP4 (both kinds), M4A, MP3, cancel. Packages: path_provider, path.

## Approved by Michael ("proceed"), Fast as the normal choice (P-9)

## Built
- Engine without Flutter: `save_options.dart`, `progress.dart`, `file_names.dart`, `download_engine.dart`,
  `core/tools/tools_runner.dart`, `disk_space.dart`; small additions to `media_info.dart` and `command_builder.dart`.
- Screen: `features/paste/` (paste, choices, progress, cancel, Open folder, Play, kind errors).
- `tool/try_download.dart` (engine without the window), `integration_test/` (the real app). Packages: path_provider, path.

## Tested on Michael's PC
- YouTube through the engine: MP4 360p H.264 (29 MB), M4A with cover, MP3 with cover saved; Cancel left no parts or programs.
- Real app with archive.org: choices, Cancel at the start of a big file, then a 45 MB save.
- YouTube later refused this connection (bot check) after many test reads; the app showed the kind message.
- Found and fixed with real downloads: a dropped line was taken for a refusal (the app read the link again and took a
  bigger file); a sound file without details was ranked above the good one, which also broke "smallest file".
- YouTube Fast 360p (AV1, 25 MB) saved after a forced stop at 95%: the rest took 7 s.
- The Wi-Fi was poor (30-330 KB/s, 8% loss) at the end, so no fair speed figure for one or more connections.
- `verify.sh --build`: all pass, 98 tests.

## Not tested
- Play / Open folder buttons, closing the window during a download, the newest release build by hand; other sites
  (Facebook, TikTok, Instagram, X, Vimeo); 1080p and 4K saves to the end; AV1 in Michael's own player.
