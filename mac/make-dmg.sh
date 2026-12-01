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

# Styled window: pink background, app on the left, Applications on the right
mkdir "$STAGE/.background"
swift scripts/dmg-background.swift "$STAGE/.background/bg.png"
RW="$(mktemp -d)/rw.dmg"
hdiutil create -volname "yPlayr" -srcfolder "$STAGE" -ov -format UDRW "$RW" >/dev/null
MNT=$(hdiutil attach "$RW" -noverify -noautoopen | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | head -1)
osascript <<OSA || echo "(could not style the window; the dmg still works)"
tell application "Finder"
  tell disk "yPlayr"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 100, 992, 628}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 110
    set background picture of opts to (POSIX file "$MNT/.background/bg.png") as alias
    set position of item "yPlayr.app" of container window to {185, 251}
    set position of item "Applications" of container window to {607, 251}
    set position of item "Read me first.txt" of container window to {396, 436}
    try
      set position of item ".background" of container window to {1200, 1200}
    end try
    try
      set position of item ".DS_Store" of container window to {1200, 1300}
    end try
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
OSA
# keep helper folders out of sight (matters if "show hidden files" is on)
chflags hidden "$MNT/.background" 2>/dev/null || true
rm -rf "$MNT/.fseventsd"
sync
hdiutil detach "$MNT" >/dev/null
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -o "$OUT" >/dev/null
echo "Created $OUT"
