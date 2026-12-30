#!/usr/bin/env bash
# MICBOL Downloader — make the files for a release in dist/: the installer, the portable zip and SHA256SUMS.txt.
# Usage (Git Bash, from anywhere):  bash tool/build_installer.sh [--no-build]   (--no-build: use the last Windows build)
# Needs Inno Setup 6 (free): winget install JRSoftware.InnoSetup --scope user
set -eu
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION=$(sed -n 's/^version: \([0-9.]*\)+.*/\1/p' pubspec.yaml)
NAME="MICBOL Downloader"
STAGE="$ROOT/dist/stage/$NAME"
RELEASE="$ROOT/build/windows/x64/runner/Release"

ISCC=""
for f in "$LOCALAPPDATA/Programs/Inno Setup 6/ISCC.exe" "/c/Program Files (x86)/Inno Setup 6/ISCC.exe"; do
  [ -z "$ISCC" ] && [ -f "$f" ] && ISCC="$f"
done
[ -n "$ISCC" ] || { echo "Inno Setup 6 is missing"; exit 1; }

# Three Microsoft files that a clean PC may not have; Flutter's docs say to put them beside the app.
VSWHERE="/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe"
VS=$(cygpath -u "$("$VSWHERE" -products '*' -latest -property installationPath | tr -d '\r')")
CRT=$(ls -d "$VS"/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT | sort -V | tail -1)

bash tool/fetch_tools.sh >/dev/null || { echo "tools are missing"; exit 1; }
if [ "${1:-}" != "--no-build" ]; then echo "… Windows build"; flutter build windows --release | tail -1; fi

echo "… collect the files"
rm -rf "$ROOT/dist/stage"
mkdir -p "$STAGE/tools"
cp -r "$RELEASE/." "$STAGE/"
cp -r tools/yt-dlp tools/*.exe "$STAGE/tools/"
if ls tools/*.dll >/dev/null 2>&1; then cp tools/*.dll "$STAGE/tools/"; fi
cp "$CRT"/{msvcp140,vcruntime140,vcruntime140_1}.dll "$STAGE/"
cp -r LICENSE LICENSES "$STAGE/"
du -sm "$STAGE" | cut -f1 | sed 's/$/ MB unpacked/'

echo "… installer + portable zip"
SETUP="MICBOL-Downloader-Setup-$VERSION.exe"
ZIP="MICBOL-Downloader-Portable-$VERSION.zip"
rm -f "dist/$SETUP" "dist/$ZIP" dist/SHA256SUMS.txt
MSYS_NO_PATHCONV=1 "$ISCC" /Qp "/DAppVersion=$VERSION" "/DStage=$(cygpath -w "$STAGE")" "$(cygpath -w installer/micbol-downloader.iss)" & A=$!
# Windows' own tar makes a normal .zip.
"/c/Windows/System32/tar.exe" -a -cf "$(cygpath -w "dist/$ZIP")" -C "$(cygpath -w "$ROOT/dist/stage")" "$NAME" & B=$!
wait $A; wait $B
(cd dist && sha256sum "$SETUP" "$ZIP" | sed 's/ \*/  /' >SHA256SUMS.txt && ls -la "$SETUP" "$ZIP" && cat SHA256SUMS.txt)
# Opens the files in Windows Sandbox (docs/clean-pc-test.md); they can't be changed from there.
printf '<Configuration><MappedFolders><MappedFolder><HostFolder>%s</HostFolder><SandboxFolder>C:\\Users\\WDAGUtilityAccount\\Desktop\\MICBOL</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder></MappedFolders></Configuration>\n' \
  "$(cygpath -w "$ROOT/dist" | sed 's/&/\&amp;/g')" >dist/Clean-PC-test.wsb
rm -rf "$ROOT/dist/stage"
# The ready app for Michael: only the newest installer, in "Flutter Apps/apps/MICBOL Downloader".
READY="$ROOT/../apps/$NAME"
mkdir -p "$READY"
cp "dist/$SETUP" "$READY/$SETUP.new" && mv -f "$READY/$SETUP.new" "$READY/$SETUP"
for old in "$READY"/MICBOL-Downloader-Setup-*.exe; do
  if [ "$old" != "$READY/$SETUP" ]; then rm -f "$old"; fi
done
echo "READY: dist/ and apps/$NAME/$SETUP"
