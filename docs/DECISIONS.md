# DECISIONS — numbered, newest last (P = PC app)

| Date | Decision | Who |
|---|---|---|
| 2026-12-29 | **P-1** Stack: Flutter desktop (Windows first), Riverpod, go_router; yt-dlp.exe + ffmpeg/ffprobe (GPL build) + deno if needed, run with `Process.start`; shared_preferences + drift; Inno Setup installer + portable zip; GitHub releases + daily update check | Plan agreed with Michael (MICBOL Player, desktop_downloader/CLAUDE.md) |
| 2026-12-29 | **P-2** Reuse the phone app's pure-Dart downloader logic (6 files + test) instead of rewriting; Android parts are not copied | Same |
| 2026-12-29 | **P-3** App code GPL-3.0, public repo; privacy by default (no analytics, no account) | Same |
| 2026-12-30 | **P-4** Name **MICBOL Downloader**; package `micbol_downloader`, ID `com.micbol.downloader`; GitHub repo `bolajigr8/micbol-desktop-downloader` | Michael |
| 2026-12-30 | **P-5** Windows first; Mac/Linux later | Michael |
| 2026-12-30 | **P-6** No code signing for now (no money spent); the download page explains the Windows warning | Michael |
| 2026-12-30 | **P-7** Free, like Plus; download page = a "For PC" section on the Plus page | Michael |
| 2026-12-30 | **P-8** Core goal: the app must be fast at downloading the option the person picks | Michael |
| 2026-12-30 | **P-9** The normal choice is Fast (smallest good file at the chosen picture size, often AV1); "Plays everywhere" (H.264) is one click away | Michael |
| 2026-12-30 | **P-10** A download never fails because the internet is gone: it waits, keeps its part and goes on by itself; unfinished downloads are kept 7 days after closing | Michael (asked for it; details in the approved D2 plan) |
| 2026-12-30 | **P-11** The app updates yt-dlp by itself (official `yt-dlp_win.zip`, SHA-256 checked, started once before use, goes back when it doesn't work), daily and when a site changed; can be switched off | Michael (approved D3 plan) |
| 2026-12-30 | **P-12** History is a small file (newest 1,000), not drift + sqlite3 (changes P-1) | Michael (approved D3 plan) |
| 2026-12-30 | **P-13** First release = 1.0.0: per-user installer (Inno Setup) + portable zip; icon = orange tile with a dark down arrow; the ffmpeg "shared" build; app updates open the release page (no installing from inside the app yet) | Michael (approved D4 plan) |
| 2026-12-31 | **P-14** Every download asks where to save (Windows' folder window), starting at the folder chosen last; can be switched off in Settings. A download keeps the folder it was given | Michael |
| 2026-12-31 | **P-15** Big YouTube files come in 2 MB pieces, four at once (`pieces.dart`); eight was not better and asks more of the site | Claude, for P-8 (measured) |
