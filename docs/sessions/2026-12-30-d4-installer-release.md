# D4 — installer, portable zip, licences, About, first release (2026-12-30)

Michael merged D3 (PR #4) and said "proceed". This is the PLAN; nothing is built before Michael approves it.

## Found while planning
- The two ffmpeg programs are 330 MB of the ~495 MB app. The "shared" package of the same build (same version, same GPL) is
  92 MB zipped instead of 205 MB. Check its speed and results before switching.
- A clean PC may miss three Microsoft files (msvcp140, vcruntime140, vcruntime140_1). Flutter's docs: put them beside the app.
- Without a signature: SmartScreen warns ("More info" -> "Run anyway"). **Smart App Control**, where it is on, blocks unsigned
  apps with no "Run anyway" for one app.
- No `LICENSE` file in the repo yet, although the app is GPL-3.0 (P-3).
- To check: the licence of the packed yt-dlp programs (they may contain GPL parts, not only Unlicense).

## Plan
1. Icon: `icon-idea` (orange tile, dark down arrow, sister of the Player icon) -> `app_icon.ico`, 16-256 px.
2. Smaller ffmpeg in `tool/fetch_tools.sh`, only if start time and results are as good as now.
3. `LICENSE` (GPL-3.0), `LICENSES/` (yt-dlp, ffmpeg, deno, Flutter packages) with exact version and source links.
4. About screen: version, rights note, licences, source code link, privacy in one sentence.
5. `installer/micbol-downloader.iss` + `tool/build_installer.sh`: build, add tools and the three Microsoft files, make Setup.exe,
   portable zip and SHA256SUMS.txt in `dist/`. Per user, no admin; Start menu, desktop shortcut optional; asks to close the app
   when it is open; uninstall never touches saved videos and asks before removing settings and history.
6. Version 1.0.0 (pubspec + `appVersion`). "Get it" keeps opening the release page; installing from inside the app comes later.
7. README for GitHub + text for the "For PC" section, kept here in `docs/`. The Plus page is in the MICBOL Player repo, which this
   project never changes: a Player session puts it in.
8. Checks: verify.sh --build; install, start, real download, upgrade over an older version, uninstall; portable zip from a folder
   with spaces; Defender scan; a clean Windows (Windows Sandbox or another PC).
9. Release: draft on GitHub first; public only after Michael tested the installer and says yes.

New tool on this PC only: Inno Setup 6.7.3 (free, via winget). No new packages in the app.

## Needs Michael
- Yes to the plan and the icon; a clean PC or Windows Sandbox (needs admin and a restart).

## "Can't you test here?" - the open D3 tests, done by Claude on this PC (2026-12-30)
- Open folder and Play (the app's own code, not the buttons): names with spaces, comma, &, brackets, emoji: right. **Fault found and
  fixed:** a comma in a path without any space (`C:\Videos\a,b.mp4`). `test/core/tools/open_with_windows_test.dart`.
- Fast (AV1) videos: Michael's `.mp4` player is VLC 3.0.23; it opens and decodes them (dav1d).
- 1080p to the end: Sintel trailer, 11 MB in 3 min 12 s on a slow line, the whole file decodes.
- Choosing a folder in the real Windows window: `integration_test/choose_folder_test.dart` + `tool/choose_folder.ps1`.
- Still not tested: Wi-Fi really off, a USB stick taken out, 4K to the end, a clean PC (this one has developer tools; Windows Sandbox
  is not turned on and needs admin rights).

## Built (Michael approved the plan and the icon, 2026-12-30)
Points 1-7. Inno Setup 6.7.3 installed for this user only.

## Checked on Michael's PC
- Installer: installs without admin (22 s), Start menu, one entry in Apps, starts, uses its own Microsoft files; refuses while the app is
  open; installing over it removes old parts; removing: saved videos stay; settings stay with "No" and go with "Yes".
- Portable zip starts from a folder with spaces (made before the ffmpeg change). Defender: no threats in either file.
- ffmpeg old against new: join, MP3 and exact cut give the same bytes at the same speed. Real part (10 s) and MP3 saved with it.
- 143 tests, analyze, Windows build. About and licences seen in the real window.

- Found by a test that failed now and then: closing the list just when a download starts gave a hidden error; fixed, with a test.

## Not tested
- A clean Windows; Windows 10; the blue SmartScreen warning; the installer's pages by hand (only silent installs).
- "Get it" (no release yet).

## Left of the plan
- Point 9: the draft release waits for the clean PC test, so 270 MB is uploaded only once.

## Where we stopped (2026-12-30)
- Michael merged D4 (PR #6). No test results from Michael yet; no draft release made.
- Michael asked about an AI notetaker for meetings: moved to its own folder `micbol-ai-notetaker`; nothing changed here for it.
