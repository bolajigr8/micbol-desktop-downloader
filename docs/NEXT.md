# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-30 · **Stage:** D3 built on branch `feat/d3-settings-history-updates`; Michael tests, then merges.

## Where we stand
- D0, D1, D2 are merged, but `main` misses `lib/core/tools/` until D3 is merged (it can't be built from GitHub before that).
- D3 works: settings, history, yt-dlp updates by itself. 140 tests and the Windows build pass.
- What was and was not tried: `docs/sessions/2026-12-30-d3-settings-history-updates.md`.

## Next 3 steps
1. Michael merges D3 (it repairs `main`) and tests it.
2. Plan D4 (installer, portable zip, licences, About, GitHub release, download page) and wait for approval.
3. Build D4.

## Open questions for Michael
- Results of the tests: Wi-Fi off during a download, close and open again, Play, Open folder, a 1080p video, choosing a folder.
- Does a Fast (AV1) file play in your usual player?
- App icon: the window still has Flutter's standard icon. Needed for D4.
- Does a Vimeo link work for you on another connection (phone hotspot)?
