#!/bin/zsh
# Packages yPlayr.app into an installer disk image: yPlayr-<version>-mac.dmg
# Usage: ./make-dmg.sh          (run ./build.sh first; the dmg lands on your Desktop)
set -e
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
APP="yPlayr.app"
[ -d "$APP" ] || { echo "Run ./build.sh first ($APP not found)"; exit 1; }
OUT="$HOME/Desktop/yPlayr-$VERSION-mac.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

ditto --norsrc --noextattr --noqtn "$APP" "$STAGE/$APP"          # clean copy, no Finder metadata
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<TXT
yPlayr $VERSION for macOS (14 or newer)

INSTALL
1. Drag yPlayr onto the Applications folder next to it.
2. Open Applications and double-click yPlayr.
   If macOS says it can't verify the app: Apple menu > System Settings > Privacy & Security,
   scroll to the message about yPlayr and click "Open Anyway" (needed only once).
3. The first time, choose your language (English, Français, Deutsch, Italiano, Español, Português, Shqip, Türkçe).
   You can change it later with the globe button.
4. Paste your free YouTube Data API v3 key when asked:
   console.cloud.google.com > new project > enable "YouTube Data API v3" > Credentials > API key.
   It is stored in your Mac's Keychain and never leaves your Mac except to talk to YouTube.

Your favorites, lists and history live in ~/Library/Application Support/YMusic/
Back up with File > Export Library. To uninstall, drag yPlayr from Applications to the Trash.
TXT

rm -f "$OUT"
hdiutil create -volname "yPlayr" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
echo "Created $OUT"
