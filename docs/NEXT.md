# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-30 · **Stage:** D2 built on branch `feat/d2-download-list` (contains D1); Michael tests, then merges.

## Where we stand
- Works: download list (two at once), pause / continue, playlists, part of a video, subtitles, goes on after a dropped line,
  unfinished downloads come back after closing. 119 tests and the Windows build pass.
- Real links saved: YouTube, X, Facebook, Instagram, TikTok. Vimeo refuses this connection.
- What was and was not tried: `docs/sessions/2026-12-30-d2-download-list.md`.

## Next 3 steps
1. Michael tests: Wi-Fi off for some minutes during a download, close and open the app, Play, Open folder, a 1080p video.
2. Michael merges (D2 contains D1, so merging D2 alone is enough).
3. Plan D3 (settings, history, updates of yt-dlp and the app) and wait for approval.

## Open questions for Michael
- Does a Fast (AV1) file play in your usual player?
- App icon: the window still has Flutter's standard icon.
- Does a Vimeo link work for you on another connection (phone hotspot)?
