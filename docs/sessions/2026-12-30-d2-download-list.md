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
7. **Goes on after the internet comes back** (Michael asked, 2026-12-30). Today: a few tries over about a minute, then
   "failed"; Try again goes on from the saved part; closing the app deletes the part. New:
   - No internet: the row says "Waiting for internet" (never "failed"), keeps its part, checks again every few seconds
     by looking up the video's own site (no other server), and goes on by itself. No limit on the waiting.
   - Pause / Continue per row keeps the part; only Cancel deletes it.
   - Closing the app, a crash or a power cut: the unfinished rows are saved in the app's folder and shown as paused at the
     next start, with "Continue all". Kept 7 days. If the site's address is too old, the link is read again and the same
     file goes on; if the site no longer has that file, it starts again and says so.
   - Saving a part of a video, and joining / converting, can't go on halfway: those steps start again.
8. Tests, then real checks: playlist of 3, part, subtitles, cancel one of two, internet off for minutes, close and reopen; one link each from Facebook,
   TikTok, Instagram, X, Vimeo.
No new packages. Finished downloads leave the list when the app closes; history is D3.
