# MICBOL Downloader (Windows PC app) — master context for Claude Code

> Read this file fully at the start of every session, then `docs/NEXT.md`. Name: **MICBOL Downloader**
> (P-4; ID `com.micbol.downloader`). Created 2026-12-29 from the plan in the MICBOL Player repo (`desktop_downloader/CLAUDE.md`).

## 0. Session memory (do this FIRST in every session)
Conversations are not kept by themselves, so the project keeps its own memory in `docs/`:
* `docs/NEXT.md` — **where we are right now**: stage, done, half-done, next 3 steps, open questions for Michael.
  **Read it at the start of every session and tell Michael in 5 lines where we stand.**
* `docs/sessions/YYYY-MM-DD-<topic>.md` — one log per working session (asked, decided, changed, tested, left undone).
  Create it at the start; append to it as you go.
* `docs/DECISIONS.md` (numbered P-1, P-2 …) + `docs/HISTORY.md` — the long-term record. `docs/GOTCHAS.md` — every
  lesson, the same day.
Update `NEXT.md` and today's session file **after every meaningful step, not only at the end** (a session can end
abruptly). Before a risky change, write the plan into the session file first.
Slash commands (in `.claude/commands/`): `/resume`, `/stage D<n>`, `/verify-all`, `/handoff`.

## 1. What the app is
A **Windows desktop app** (Mac/Linux maybe later) that saves videos and sound from public links (YouTube, Facebook,
TikTok, Instagram, X, Vimeo …) to the PC, so people can watch offline or copy the files to a phone. It is the PC
sibling of the downloader inside **MICBOL Player Plus** (the Android app) and behaves the same way:
* Paste (Ctrl+V anywhere) or drag a link in. The site is recognised from the link; tracking bits are removed.
* Show title, picture, length and **every choice with its size** (1080p / 720p / 360p video; sound only as MP3 or
  M4A). A recommended choice is marked and explained in plain words (length, free disk space).
* Options: part of a video (from–to), which items of a playlist, subtitles, the save folder.
* A download list: progress, speed, time left, pause / cancel / retry, "Open folder" / "Play" when done.
* Clear, kind error messages: private, needs login, age limit, not in your country, live, no space, no internet.
* Nothing is collected. No account. No adverts.

**People:** Owner **Michael (MICBOL)**, Windows 11 + Git Bash, Nigeria. He wants complete, working, error-free
results and plain-language explanations (he is not a Windows/C++ specialist). **Claude Code builds it; Michael decides
and tests on his PC.** Use they/them for anyone whose pronouns are not known.

**Sister projects (same owner, same habits):**
* **MICBOL Player** — `C:\Users\MICBOL\Desktop\Flutter Apps\micbol-player` (private repo
  https://github.com/bolajigr8/micbol-player). The Android app; its `lib/features/downloader/` is the phone downloader.
  Read its `CLAUDE.md`, `docs/GOTCHAS.md` and `docs/DECISIONS.md` (D-40 Plus edition, D-41 websites) when useful.
  **Never change files there from this project** — copy what you need.
* **MICBOL Player Plus** public GPL source: https://github.com/bolajigr8/micbol-player-plus · page
  https://micbolplayerplus.micbol.org (its source is `landing/plus/` in the micbol-player repo).

## 2. Stack (decided — P-1 in DECISIONS.md — unless Michael changes it)
| Part | Choice | Why |
|---|---|---|
| App | **Flutter 3.47.6 desktop (Windows)**, Riverpod 3, go_router | Same as MICBOL Player; the downloader logic is reused (section 3) |
| Downloader | **yt-dlp.exe** (official standalone build; packed: GPLv3+) | The engine Plus uses; the unpacked `yt-dlp_win.zip`; the app updates it (P-11), never with `-U` |
| Media tools | **ffmpeg.exe + ffprobe.exe** (Windows **GPL shared** build, 9.1: the .dll files belong next to them; pin month-end builds only, see `tool/fetch_tools.sh`) | Joins video+sound, MP3/M4A, cuts parts, covers |
| YouTube helper | **deno.exe** if yt-dlp needs a JavaScript runtime (it does for many YouTube formats since late 2025) — yt-dlp finds it by itself in the same folder on Windows; `command_builder.dart` does NOT pass `--js-runtimes` (it only refuses it from the person), so D1 adds the exact path | Min. deno 2.3 (yt-dlp wiki EJS, 2026-12-30) |
| Running tools | `dart:io` `Process.start`, reading yt-dlp `--newline --progress-template` lines | No native plugin needed |
| Storage | `shared_preferences` (settings), small JSON files (download list, history; P-12) | Enough for 1,000 rows, no generated code |
| Installer | **Inno Setup 6** (free) → `MICBOL-Downloader-Setup-x.y.z.exe` + portable `.zip` | Small, per-user install, no Store |
| Updates | Daily check of the GitHub "latest release" → offer the new version; yt-dlp is updated by the app (P-11) | Sites change weekly |

This PC already has what Windows builds need: `flutter doctor` shows **Visual Studio Build Tools 2026** ✓ (2026-12-29).
Every new package: check pub.dev date, open issues, licence and **Windows support** first; list it in the summary.

## 3. Reuse from MICBOL Player (copy, don't rewrite)
`lib/core/download/` started as a copy (micbol-player commit `35e736b`, 2026-12-29; moved in D0) of the phone app's
**pure-Dart downloader logic — no Flutter imports** — with its test in `test/core/download/`:
| File | What it does |
|---|---|
| `sites.dart` | Finds the site from a link (20 sites), cleans tracking bits |
| `command_builder.dart` | yt-dlp options per choice (formats, MP3/M4A, part, playlist items, retry ladder steps; refuses unsafe typed options) |
| `media_info.dart` | Reads yt-dlp `--dump-json` into formats with sizes |
| `download_choice.dart` | The choices shown to the person |
| `advice.dart` | The recommendation and its plain-words reason |
| `failure.dart` | yt-dlp errors → kind messages + the retry ladder (update, other YouTube clients, simpler formats, wait on 429, IPv4) |
| `downloader_logic_test.dart` | Their 64 tests |
PC changes: the phone's "Wi-Fi vs mobile data" advice becomes "free disk space"; the save folder is
`Downloads\MICBOL Downloader` (or the person's choice); options the phone refuses (`--exec` and similar) stay refused.
Also copy this helper (from micbol-player `lib/features/editor/logic/edit_list.dart`) for safe Windows file names:
```dart
/// Removes characters that can't be in a file name and trims it to a sensible length.
String cleanFileName(String name) {
  var s = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length > 80) s = s.substring(0, 80).trim();
  while (s.startsWith('.')) { s = s.substring(1).trim(); }
  return s; // Windows also forbids CON, PRN, AUX, NUL, COM1-9, LPT1-9 and a trailing dot/space: handle those too.
}
```
**Do not copy** the Android parts (`downloader_channel.dart`, Kotlin `Downloader.kt`, youtubedl-android).

## 4. Folder plan (parts not there yet come in later stages)
```
micbol-downloader/            ← the git repo and the Flutter app root
  CLAUDE.md  docs/  .claude/
  tool/        verify.sh (pub get + analyze + test + table), fetch_tools.sh (yt-dlp/ffmpeg/deno with SHA-256), build_installer.sh
  lib/
    app/            theme (own look, MICBOL colours), router
    core/download/  reused logic (section 3) + tools_runner.dart (Process.start, progress parsing, cancel, kill tree)
    core/tools/     where the tools live, version check, self-update
    features/       paste, choices, downloads, history, settings, about (licences + source link)
  windows/          Flutter runner (icon, single instance, minimum window size)
  tools/            yt-dlp.exe, ffmpeg.exe, ffprobe.exe + .dll files, deno.exe — NOT in git (fetched by tool/fetch_tools.sh)
  installer/        micbol-downloader.iss (Inno Setup)
  test/
```
Conventions as in MICBOL Player: feature-first folders; pure logic has **no Flutter imports** (fast unit tests);
colours/text styles only from `lib/app/theme/`; long work never blocks the UI; every tool call returns a result or a
clear error code, never crashes the app.

## 5. Non-negotiable rules
1. **Enhance, don't rewrite.** Inspect code before editing; keep what works.
2. **Never read or print secrets**: `.env*`, `*.pfx`/`*.p12` (code-signing), passwords, tokens. Never commit them. If
   one is needed, tell Michael which value to set and where.
3. **Never touch the user's files** except the new downloads; never overwrite an existing file (add " (2)").
4. **Prove it works.** `bash tool/verify.sh` (analyze must report NO issues; warnings count) + a real download on
   Windows before saying "done". Never mark something complete that you did not run. Say what you could NOT test.
5. **Small, reversible stages** (section 8). Plan first and **wait for Michael's approval** on anything touching
   money, code signing, the update mechanism, licences or the app's name/ID. Then implement, verify, update docs.
6. **Git workflow:** branch by type — `feat/…`, `fix/…`, `chore/…`, `docs/…`, `refactor/…`, `test/…` (never
   `claude/…`). Before pushing: `git fetch origin` → `git merge origin/main` → resolve conflicts (keep both sides'
   intent) → `bash tool/verify.sh` → `git push -u origin <branch>` → give Michael
   `https://github.com/bolajigr8/<repo>/compare/main...<branch>`. **Michael merges** ("Create a merge commit").
   Never push to `main`, never force-push, never delete remote branches. After a merge: `git switch main && git pull`.
   (The very first commit of a brand-new repo is the one exception: `main` is created by the initial push — ask first.)
7. **Privacy by default.** No analytics, no crash service, no account. The only network calls: the links the person
   pastes, GitHub (update check, tool downloads). Logs never contain the person's links or file paths in release.
8. **Simple, kind words** in the app (everyday users). No technical errors on screen ("Couldn't save this video", not
   "exit code 1"). Times shown as `1:05:09`.
9. **No copying another product's identity.** Our own name, icon and look; no YouTube/TikTok logo as the app's identity.
10. At the end of every stage run `/handoff`.
11. **The ready app always goes to `C:\Users\MICBOL\Desktop\Flutter Apps\apps\MICBOL Downloader\`** (Michael, 2026-12-31): only the
    newest installer. `tool/build_installer.sh` puts it there; tell Michael that path.

## 6. Licences and legal (must be right before the first release)
* App code: **GPL-3.0**, repo **public** (matches Plus and the GPL ffmpeg build).
* yt-dlp: Unlicense, but its packed Windows program has GPLv3+ parts (as a whole GPLv3+; checked 2026-12-30). ffmpeg GPL build → fine because the app is GPL. deno: MIT. Ship `LICENSES/` with each tool's
  licence + source link; About screen lists them.
* About screen + download page: a short **rights note** — only download what you own or have permission to save;
  respect each site's terms (same words as the Plus page).

## 7. Windows details
* **Code signing: not for now (P-6; costs money, Michael decides).** Without it SmartScreen says "Windows protected
  your PC" → "More info → Run anyway". Options: a certificate (~$70–300/yr) or Azure Trusted Signing (~$10/month).
  Without it, explain on the download page.
* Antivirus may flag `yt-dlp.exe`: use official builds only, verify SHA-256, explain on the page.
* File names: `cleanFileName` + Windows reserved names + long paths. Titles with emoji and `:` must work.
* Single instance (a second launch focuses the first window). Minimum window size so nothing overlaps.
* Per-user install (no admin), Start menu shortcut, uninstall leaves downloads alone.
* Cancelling must kill yt-dlp **and** the ffmpeg it started (`taskkill /T /F /PID`), and remove `.part` files.
* Run the tools with `runInShell: false` and arguments as a list (never one string) — no shell injection from links.

## 8. Stages
| Stage | What | Done when |
|---|---|---|
| D0 | `git init`, `flutter create --platforms=windows` (P-4), docs, verify.sh, fetch_tools.sh, reused logic + its tests green, repo on GitHub | analyze + tests pass, the empty app opens on Windows |
| D1 | Paste → info → choices with sizes → one download with progress, cancel, open folder | a YouTube MP4 and an MP3 saved on Michael's PC |
| D2 | Download list, 2–3 at once, retry ladder, kind errors, playlists, part of a video, subtitles | the testing list (section 10) passes |
| D3 | Settings (folder, default quality, dark/light), history, yt-dlp self-update, app update check | an old yt-dlp updates itself |
| D4 | Installer + portable zip, licences, About, GitHub release, download page | installed on a clean PC |
| Later | Mac/Linux, tray mode, "send to phone" (QR code over Wi-Fi) | when Michael asks |

## 9. Repo, release, download page
* Repo: https://github.com/bolajigr8/micbol-desktop-downloader (created 2026-12-30, **public**, P-3).
* Releases on GitHub: installer `.exe`, portable `.zip`, `SHA256SUMS.txt`.
* Download page: a "For PC" section on micbolplayerplus.micbol.org (P-7).
  The **Google Play site (micbolplayer.micbol.org) never links to it** (Play policy, MICBOL Player D-41).

## 10. Testing (before every release)
* Sites: YouTube (video, short, playlist, sound only, part), Facebook, TikTok, Instagram, X, Vimeo; a private and an
  age-limited link (kind message); no internet; disk full (small USB stick); a title with emoji and `:`.
* Clean Windows 10 and 11 (PC or VM): install, first run, update check, uninstall. Windows Defender scan of the installer.

## 11. Known gotchas (copy new ones to docs/GOTCHAS.md the same day)
See `docs/GOTCHAS.md` — it starts with the Windows/Git Bash lessons from MICBOL Player.
