<img src="assets/icon.png" width="96" alt="">

# MICBOL Downloader

A free Windows app that saves videos and sound from public links to your PC, so you can watch offline.

- Paste a link, see every choice with its size, and pick: video (1080p, 720p, 360p …) or sound only (M4A, MP3).
- Playlists, a part of a video, subtitles, up to three downloads at once.
- When the internet drops, a download waits and goes on by itself.
- No account, no adverts, nothing is collected.

**Please download only what you may keep:** your own videos, videos that are free to share, or with the owner's
permission. Respect the rules of each site.

## Get it
Windows 10 or 11, 64-bit. From the [latest release](https://github.com/bolajigr8/micbol-desktop-downloader/releases/latest):
- **MICBOL-Downloader-Setup-….exe** installs the app. No admin password needed.
- **MICBOL-Downloader-Portable-….zip** needs no installing: unpack it and open `micbol_downloader.exe`. Settings and
  history are kept in your Windows user folder, not in the app's folder.

**Windows shows a blue warning** ("Windows protected your PC"), because the app is not signed: signing costs money every
year. Choose **More info**, then **Run anyway**. You can compare the file with `SHA256SUMS.txt` first. If **Smart App Control**
is on (some Windows 11 PCs), Windows blocks every unsigned app it doesn't know, and there is no "Run anyway".

## Build it
Needs Flutter with Windows support, Git Bash and, for the installer, Inno Setup 6.
```
bash tool/fetch_tools.sh       # yt-dlp, ffmpeg, deno (checked by SHA-256)
flutter run -d windows
bash tool/verify.sh --build    # every check
bash tool/build_installer.sh   # installer + portable zip in dist/
```

## Licence
GNU GPL, version 3 ([LICENSE](LICENSE)). The programs that come with it: [LICENSES](LICENSES/README.txt).
