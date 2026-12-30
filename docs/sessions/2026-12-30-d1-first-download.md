# 2026-12-30 — D1 first download

## Asked
Michael: proceed (D0 merged, repo now public); "make the app fast in downloading with selecting the options we want".

## Measured on Michael's PC (another build was using 100% of the processor, so times are rough)
- yt-dlp start: single .exe 9.6 / 5.5 / 4.5 s; unpacked `yt-dlp_win.zip` 3.7 / 2.0 / 1.7 s.
- Reading a YouTube link: .exe 13.3 s; unpacked 8.2 s (one run each, deno path set).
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
