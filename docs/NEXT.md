# NEXT — where we are (update after every meaningful step)

**Date:** 2026-12-31 · **Stage:** D4 merged; Michael tries 1.0.0 and asked for 3 changes, built on `feat/ask-folder-faster-downloads`. NOT released.

## Where we stand
- Installer and portable zip are in `dist/` (made by `tool/build_installer.sh`, not in git). 151 tests pass.
- The 3 changes (folder question, room under the button, faster YouTube): `docs/sessions/2026-12-31-folder-speed.md`.
- What was and was not tried in D4: `docs/sessions/2026-12-30-d4-installer-release.md`.

## Next 3 steps
1. Michael merges the branch and installs the new file from `dist/` over the old one; then a clean Windows (`docs/clean-pc-test.md`). Fix what they find.
2. Build again from `main`, make a draft release 1.0.0; public only after Michael says yes.
3. "For PC" section on the Plus page, in a MICBOL Player session (`docs/for-pc-section.md`).

## Not part of this project
- Michael's AI notetaker idea has its own folder, `../micbol-ai-notetaker` (its `CLAUDE.md` has everything). Work on it there.

## Open questions for Michael
- Wi-Fi really off for a few minutes during a download (Claude tested only a cut line of 45 s).
- Can you turn on Windows Sandbox, or is there another PC to test on?
- Does a Vimeo link work for you on another connection (phone hotspot)?
