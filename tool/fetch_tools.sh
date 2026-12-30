#!/usr/bin/env bash
# MICBOL Downloader — download the helper programs into tools/ (not in git).
# Usage (Git Bash, from anywhere):  bash tool/fetch_tools.sh
# Every download is pinned to one version and checked by SHA-256; a wrong file is refused.
# To update a tool: change its version, URL and SHA-256 here (the values are on the GitHub release page).
# ffmpeg: use a MONTH-END build — the daily ones are deleted after about two weeks.
set -eu
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS="$ROOT/tools"
DL="$TOOLS/.download"
mkdir -p "$DL"

# The unpacked yt-dlp (.zip) starts about 3 times faster than the single yt-dlp.exe.
YTDLP_URL="https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.12/yt-dlp_win.zip"
YTDLP_SHA="838224680e56894d2873fad6441c29a6f52641d96f7ecfd03dd3c799be53a9d7"

DENO_URL="https://github.com/denoland/deno/releases/download/v2.9.10/deno-x86_64-pc-windows-msvc.zip"
DENO_SHA="a450f28de01bcad49005eb4a1963883e871c19a0a1f642292882e5d079f3482d"

# "shared": ffmpeg and ffprobe use the same .dll files, so together they are less than half the size.
FFMPEG_URL="https://github.com/FFmpeg-Builds/FFmpeg-Builds/releases/download/autobuild-2026-11-30-12-45/ffmpeg-n9.1-7-gb19b76de55-win64-gpl-shared-9.1.zip"
FFMPEG_SHA="65b78c3dd8e2885e1ac98f8ff39ae04fde4d88e9373fe30f24b87a4644ff3df4"

# fetch <name> <url> <sha256> <file> <exe…> — nothing is replaced unless the download has the right SHA-256.
fetch() {
  local name="$1" url="$2" sha="$3" file="$DL/$4" stamp="$DL/$1.sha256" exe inside have=1
  shift 4
  for exe in "$@"; do [ -s "$TOOLS/$exe" ] || have=0; done
  if [ $have -eq 1 ] && [ "$(cat "$stamp" 2>/dev/null)" = "$sha" ]; then
    echo "$name: already here"
    return 0
  fi
  # A complete download left by an earlier run is used again.
  if ! echo "$sha *$file" | sha256sum -c --status - 2>/dev/null; then
    echo "$name: downloading…"
    curl -fsSL --retry 3 --connect-timeout 30 -o "$file" "$url" || { echo "$name: DOWNLOAD FAILED"; return 1; }
  fi
  if ! echo "$sha *$file" | sha256sum -c --status -; then
    rm -f "$file"
    echo "$name: WRONG SHA-256 — file refused"
    return 1
  fi
  case "$file" in
    */yt-dlp.zip) # a whole folder: unpack it beside the old one, then swap
           rm -rf "$DL/yt-dlp.new" "$DL/yt-dlp.old"
           unzip -q "$file" -d "$DL/yt-dlp.new" || return 1
           rm -f "$TOOLS/yt-dlp.exe" # the single file used before D1 (Git Bash mixes it up with the folder)
           [ ! -d "$TOOLS/yt-dlp" ] || mv "$TOOLS/yt-dlp" "$DL/yt-dlp.old" || return 1
           mv "$DL/yt-dlp.new" "$TOOLS/yt-dlp" || return 1
           rm -rf "$DL/yt-dlp.old" "$file" ;;
    *.zip) for exe in "$@"; do
             # The full name inside the zip: in Git Bash's unzip a * does not match across folders.
             inside=$(unzip -Z1 "$file" | tr -d '\r' | grep -E "(^|/)${exe//./\\.}\$" | head -1)
             [ -n "$inside" ] || { echo "$name: $exe is not in the zip"; return 1; }
             unzip -p "$file" "$inside" >"$DL/$exe.new" && mv -f "$DL/$exe.new" "$TOOLS/$exe" || return 1
           done
           # The .dll files ffmpeg needs (older ones go away first).
           if [ "$name" = ffmpeg ]; then
             rm -rf "$DL/dll.new" && mkdir "$DL/dll.new" || return 1
             unzip -Z1 "$file" | tr -d '\r' | grep -E '/bin/[^/]+\.dll$' >"$DL/dll.txt" || { echo "ffmpeg: no .dll files in the zip"; return 1; }
             while read -r inside; do unzip -qj "$file" "$inside" -d "$DL/dll.new" </dev/null || return 1; done <"$DL/dll.txt"
             rm -f "$TOOLS"/*.dll && mv "$DL/dll.new"/*.dll "$TOOLS/" || return 1
             rm -rf "$DL/dll.new" "$DL/dll.txt"
           fi
           rm -f "$file" ;;
    *) echo "$name: unknown file type"; return 1 ;;
  esac
  echo "$sha" >"$stamp"
  echo "$name: OK"
}

fetch yt-dlp "$YTDLP_URL" "$YTDLP_SHA" yt-dlp.zip yt-dlp/yt-dlp.exe & A=$!
fetch deno "$DENO_URL" "$DENO_SHA" deno.zip deno.exe & B=$!
fetch ffmpeg "$FFMPEG_URL" "$FFMPEG_SHA" ffmpeg.zip ffmpeg.exe ffprobe.exe & C=$!
FAILED=0
for job in $A $B $C; do wait "$job" || FAILED=1; done
[ $FAILED -eq 0 ] || { echo "SOME TOOLS ARE MISSING"; exit 1; }

chmod +x "$TOOLS"/*.exe
echo
# The app reads this file, so it need not start yt-dlp to know its version.
"$TOOLS/yt-dlp/yt-dlp.exe" --version | tr -d '\r' >"$TOOLS/yt-dlp/version.txt"
echo "yt-dlp   $(cat "$TOOLS/yt-dlp/version.txt")"
"$TOOLS/deno.exe" --version | head -1 | tr -d '\r'
"$TOOLS/ffmpeg.exe" -hide_banner -version | head -1 | tr -d '\r'
"$TOOLS/ffprobe.exe" -hide_banner -version | head -1 | tr -d '\r'
echo "ALL TOOLS READY"
