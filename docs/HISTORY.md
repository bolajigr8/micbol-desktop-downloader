# HISTORY

## 2026-12-29 — Folder created
- From the MICBOL Player plan (`desktop_downloader/CLAUDE.md`, PR #25). CLAUDE.md, docs/, .claude/ (settings + /resume,
  /stage, /verify-all, /handoff), reuse_from_micbol_player/ (6 logic files + test, micbol-player 35e736b), .gitignore.
- No Flutter app and no git repo yet (stage D0). Open questions in NEXT.md.

## 2026-12-30 — D0: empty Windows app
- git repo started; Flutter 3.47.6 Windows app `micbol_downloader`; window 1000×720, smallest 720×560, MICBOL colours.
- Phone logic moved to `lib/core/download/` unchanged, 64 tests pass; 2 new tests open the app (light and dark).
- Packages: flutter_riverpod 3.5.0, go_router 18.2.1. Scripts: `tool/verify.sh`, `tool/fetch_tools.sh`.
- Decisions P-4 to P-7. Checked on Michael's PC: release build, open, shrink, close.
- Tools fetched and checked: yt-dlp 2026.12.12, deno 2.9.10, ffmpeg/ffprobe 9.1 (30 Nov 2026 build).
- Left: app icon, single instance (section 7).

## 2026-12-30 — D1: one video or its sound
- Paste -> choices with sizes (Fast / Plays everywhere) -> progress, Cancel, Play, Open folder; kind errors; never overwrites.
- Speed: unpacked yt-dlp, YouTube light route first, the link is read once, exact smallest files, resume after a drop.
- Packages: path_provider 2.1.7, path 1.9.1 (BSD-3), integration_test (Flutter). 98 tests. Decisions P-8, P-9.
- Left: see "Not tested" in the session file; single instance; app icon.

## 2026-12-30 — D2: download list
- List with pause / continue / cancel / try again, two at once; playlists, part of a video, subtitles; goes on after the
  internet comes back; unfinished downloads kept 7 days; a site's request for a break makes the whole site wait.
- Helper programs end with the app (Windows job object); only one window. No new packages. 119 tests.
- Decision P-10. Left: see "Not working / not tested" in the session file; app icon.

## 2026-12-30 — D3: settings, history, updates
- Settings (folder, usual choice, 1-3 at once, look, history, updates), History (search, download again), yt-dlp updated by the
  app, a line when a newer app is out. 140 tests.
- Packages: shared_preferences 2.5.6, file_selector 1.1.0 (BSD-3, Flutter team). Decisions P-11, P-12.
- Fixed: `lib/core/tools/` was missing from the repo since D1.
- Left: see "Not tested" in the session file; app icon.

## 2026-12-30 — D4: installer, licences, About (release not published yet)
- Icon (`tool/make_icon.ps1`), About with all licences, `LICENSE` + `LICENSES/`, version 1.0.0.
- `tool/build_installer.sh` + `installer/micbol-downloader.iss`: Setup 116 MB, portable zip 158 MB, SHA256SUMS.txt.
- ffmpeg "shared" build: same files made, same speed, tools folder 467 -> 324 MB.
- Fixed: Play / Open folder with a comma in a path without spaces. 143 tests. Decision P-13. No new packages in the app.
- Left: clean PC test, release on GitHub, "For PC" on the Plus page (`docs/for-pc-section.md`).

## 2026-12-31 - after D4, from Michael's own use
- Folder question at every download (P-14), YouTube in pieces (P-15), room under the button, ready installer in the apps folder.
- Fixed: TED videos had no sound. Known: YouTube can refuse only the subtitles. 143 -> 152 tests. No new packages.
