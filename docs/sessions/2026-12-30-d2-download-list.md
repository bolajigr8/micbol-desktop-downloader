# 2026-12-30 — D2 download list, playlists, part of a video, subtitles

## Asked
Michael: write the dropped-line bug into MICBOL Player's docs; go on to the next stage.

## Done
- MICBOL Player: added to `docs/GOTCHAS.md` and `docs/NEXT.md` (branch feat/show-features, not committed). No code changed.

## Tried before planning (Michael's PC, poor Wi-Fi)
- Part 1:00-1:30 of a 25 MB video: only 1.2 MB, 19 s, correct length. yt-dlp shows no percent on the way: read ffmpeg's
  `time=` lines. An exact cut (`--force-keyframes-at-cuts`) took the same for 30 s at 360p but makes the picture again.
- A 16-video YouTube playlist: titles and lengths in 2.7 s, no sizes.
- The test video has no written subtitles, but automatic ones in 157 languages.

## Plan (waits for Michael's approval)
1. Download list: each video or playlist item is its own row (waiting, saving, done, failed) with cancel / retry / remove.
   A new link can be pasted while others download.
2. Two at a time as standard. The next item is read while others download. Longer pauses after "too many requests" or a
   robot check, and the whole site waits, not only one row.
3. Playlists: "This video" or "Whole list"; tick items or type 1-5, 8; one choice for all (size / sound, Fast / Plays
   everywhere); saved in a folder with the list's name, numbered. Asks first above 50 items.
4. Part of a video: from-to boxes; downloads only that part; name ends with the times.
5. Subtitles: off as standard; one language; written ones first, automatic ones marked. Put inside the MP4. A problem with
   subtitles never stops the video.
6. Retry ladder per row (already in the engine).
7. Tests, then real checks: playlist of 3, part, subtitles, cancel one of two, line drop; one link each from Facebook,
   TikTok, Instagram, X, Vimeo.
No new packages. The list is kept only while the app is open; keeping history is D3.
