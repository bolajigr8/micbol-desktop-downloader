# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-30 · **Stage:** D1 built on branch `feat/d1-first-download`; Michael tests and merges.

## Where we stand
- The app saves one video (MP4) or its sound (M4A / MP3) with sizes, progress, Cancel, Play and Open folder.
- `bash tool/verify.sh --build`: all pass, 98 tests. Real YouTube saves (H.264, AV1, M4A, MP3) through the engine, and
  archive.org through the real app window.
- Not tested yet: see the end of `docs/sessions/2026-12-30-d1-first-download.md`.

## Next 3 steps
1. Michael tests on this PC (Play, Open folder, a 1080p video, closing during a download, other sites).
2. Michael merges `feat/d1-first-download`.
3. `/stage D2` (download list, playlists, part of a video, subtitles).

## Open questions for Michael
- Does a Fast (AV1) file play in your usual player?
- App icon: the window still has Flutter's standard icon.
- The dropped-line mistake is also in the phone app: fix it there too?
