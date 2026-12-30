# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-30 · **Stage:** D1 planned on branch `feat/d1-first-download`; waits for Michael's approval.

## Where we stand
- D0 merged (PR 1). The app opens but cannot download yet. The repo is public.
- Speed measured and D1 plan written: `docs/sessions/2026-12-30-d1-first-download.md`.

## Next 3 steps
1. Michael approves the D1 plan and picks the normal choice: Fast or Plays everywhere.
2. Build D1, with a real MP4 and MP3 on Michael's PC.
3. Michael tests and merges.

## To remember for D1
- Add `--js-runtimes deno:<path>`, `-P` work folder, `--progress --newline --no-quiet` (see Downloader.kt in MICBOL Player).
- Never overwrite: add " (2)" to the name. `cleanFileName` + Windows reserved names.

## Open questions for Michael
- D1: is Fast (smaller file) or Plays everywhere (H.264) the normal choice?
- App icon: the window still has Flutter's standard icon.
- The empty folder `reuse_from_micbol_player/` can be deleted by hand (its files were moved).
