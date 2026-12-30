# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-30 · **Stage:** D0 built and checked on branch `feat/d0-setup` (not pushed yet).

## Where we stand
- The app opens on Windows with a "Paste a link" screen that does nothing yet. It cannot download.
- `bash tool/verify.sh --build`: all pass, 66 tests (64 reused + 2 new).
- yt-dlp 2026.12.12 and deno 2.9.10 fetched and SHA-256 checked. **ffmpeg/ffprobe: download still running, not checked.**

## Next 3 steps
1. Michael runs the first push of `main` (`git push -u origin main`; Claude is not allowed to push `main`).
2. Claude pushes `feat/d0-setup`; Michael merges it.
3. `/stage D1` (plan first).

## To remember for D1
- Add `--js-runtimes deno:<path>`, `-P` work folder, `--progress --newline --no-quiet` (see Downloader.kt in MICBOL Player).
- Never overwrite: add " (2)" to the name. `cleanFileName` + Windows reserved names.

## Open questions for Michael
- Make the GitHub repo public (needed before the first release, P-3).
- App icon: the window still has Flutter's standard icon.
- The empty folder `reuse_from_micbol_player/` can be deleted by hand (its files were moved).
