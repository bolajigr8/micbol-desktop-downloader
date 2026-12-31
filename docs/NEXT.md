# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-31 · **Stage:** D4 built and merged; Michael uses 1.0.0 every day. It is NOT released: nothing is public.

## Where we stand
- Newest installer: `../apps/MICBOL Downloader/MICBOL-Downloader-Setup-1.0.0.exe` (built 2026-12-31 01:11; SHA-256 starts `fbaae1cc`). Portable zip in `dist/`.
- In it since D4: asks for the folder at every download, room under the button, YouTube in 4 pieces at once (about twice as fast), sound on
  TED fixed, a clear line when a site refuses the subtitles. 152 tests pass.
- The first three are merged (PR #7), and so is the apps folder rule. The TED / subtitle fix: merged.
- Details, and what was not tried: `docs/sessions/2026-12-31-folder-speed.md`, `docs/sessions/2026-12-30-d4-installer-release.md`.
- Build leftovers were deleted: the next Windows build takes some minutes longer.

## Next 3 steps
1. Michael tries the newest installer, and it is tried on one other Windows 10/11 PC or in Windows Sandbox (`docs/clean-pc-test.md`).
2. Build again from `main`, make a draft release 1.0.0 (Michael has not said yes to the upload yet); public only after Michael says yes.
3. "For PC" section on the Plus page, in a MICBOL Player session (`docs/for-pc-section.md`).

## Not part of this project
- Michael's AI notetaker idea has its own folder, `../micbol-ai-notetaker` (its `CLAUDE.md` has everything). Work on it there.

## Open questions for Michael
- YouTube subtitles: refused on this connection on 2026-12-31; do they come on another day or a phone hotspot?
- Wi-Fi really off for a few minutes during a download (Claude tested only a cut line of 45 s).
- Does a Vimeo link work for you on another connection (phone hotspot)?
