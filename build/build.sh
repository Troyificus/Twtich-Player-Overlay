#!/usr/bin/env bash
# Builds dist/NowPlayingOverlay.zip (Windows x64) from this repository. Runs on Linux.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ELECTRON=33.2.1
VERSION="$(node -p "require('$ROOT/package.json').version")"
OUT="$ROOT/dist/NowPlayingOverlay"

rm -rf "$ROOT/dist" && mkdir -p "$OUT"
cd "$ROOT/dist"
curl -sSL -o electron.zip "https://github.com/electron/electron/releases/download/v$ELECTRON/electron-v$ELECTRON-win32-x64.zip"
curl -sSL -o SHASUMS256.txt "https://github.com/electron/electron/releases/download/v$ELECTRON/SHASUMS256.txt"
grep " \*electron-v$ELECTRON-win32-x64.zip" SHASUMS256.txt | sed "s# \*electron-v$ELECTRON-win32-x64.zip#  electron.zip#" | sha256sum -c -

cd "$OUT"
unzip -q ../electron.zip
rm -f resources/default_app.asar
mv electron.exe "Now Playing Overlay.exe"
mkdir -p resources/app
cp -r "$ROOT"/{package.json,main.js,server.js,preload-capture.js,capture.html,media.ps1,public} resources/app/
(cd resources/app && npm install --omit=dev --no-audit --no-fund --no-package-lock)
cp "$ROOT/build/README.txt" README.txt

(cd "$ROOT/build" && npm install --no-audit --no-fund --no-save --no-package-lock resedit@2.0.3 pe-library@1.0.1 \
  && APP_VERSION="$VERSION" node seticon.mjs "$OUT/Now Playing Overlay.exe")

cd "$ROOT/dist"
rm -f electron.zip SHASUMS256.txt
zip -qr -9 NowPlayingOverlay.zip NowPlayingOverlay
ls -la NowPlayingOverlay.zip
