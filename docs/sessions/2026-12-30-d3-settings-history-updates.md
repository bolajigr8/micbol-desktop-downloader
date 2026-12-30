# 2026-12-30 — D3 settings, history, updates

## Asked
Michael: "proceed" after D2 (merged, PR #3).

## Tried before planning (on a copy, not in tools/)
- `yt-dlp -U` / `--update-to` on the unpacked yt-dlp works, but puts the single 23 MB `yt-dlp.exe` in place of the 10 MB
  unpacked one and leaves `_internal` as it was. Start time on a busy PC: 7-9 s before, 14-27 s after. So the app must not use it.
- The release has `yt-dlp_win.zip` (24 MB) and `SHA2-256SUMS`; `https://github.com/yt-dlp/yt-dlp/releases/latest` redirects
  to the newest version's page, so the check needs no account and little data.

## Plan (waits for Michael's approval)
1. Settings screen (gear at the top): save folder (choose / back to the normal one); usual choice (Recommended, a size, or
   sound MP3 / M4A); Fast or Plays everywhere; usual subtitles; 1, 2 or 3 at once; look (as Windows, light, dark); keep
   history on / off; automatic updates on / off. A new folder counts for new downloads only; an unplugged drive is told kindly.
2. History screen: title, choice, date, size; Play, Open folder, Download again; search; remove one / clear all (never deletes the
   files). Says so when the file was moved or deleted. Only on this PC; the newest 1,000.
   Stored in a small file like the download list, NOT drift + sqlite3 (changes P-1): two packages and generated code
   less, enough for 1,000 rows.
3. yt-dlp update by the app itself:
   - once a day, and at once when a download fails because the site changed (then that download is tried again once);
   - gets the official zip from GitHub, checks its SHA-256, unpacks it in the app's own folder, starts it once as a test, and
     only then uses it. Running downloads finish with the old one;
   - the one before is kept: if the new one doesn't start, the app goes back by itself. No internet: nothing is shown;
   - the SHA-256 comes from the same GitHub release: it catches damaged files, not a hacked yt-dlp project.
   - ffmpeg and deno only change with a new version of the app.
4. App update: once a day looks at the latest release of our own repo. A newer one: a quiet line "Version x is ready" with
   "Get it", which opens the release page in the browser. Nothing installs by itself. Downloading and starting the installer comes
   with D4, when there is one.
5. Tests, then a real check: start with yt-dlp 2026.12.06 and see the app update itself to the newest and save a video.
New packages: shared_preferences 2.5.6, file_selector 1.1.0 (both by the Flutter team, support Windows).
