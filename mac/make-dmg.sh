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

ABOUT
yPlayr is a small, quiet companion for the music you already love on YouTube. There is no need to open
YouTube in a browser: you search for a song, press play, and let it run from a tiny player in the corner of
your screen. Build a queue, keep your favorites, group songs into your own lists, read the lyrics, set a
sleep timer, and roll the window up when you just want the music.

The sound still comes from YouTube's own official embedded player, so nothing is ripped or downloaded and
the artists are credited as usual. Your favorites and lists stay on your own Mac.

WHAT YOU NEED: A YOUTUBE API KEY
To search YouTube, yPlayr needs a free YouTube Data API v3 key of your own:
  1. Go to console.cloud.google.com and create a project.
  2. Enable "YouTube Data API v3".
  3. Under Credentials, create an API key.
  4. Paste it into yPlayr the first time you start it (later: Settings).
The key is stored in your Mac's Keychain and only used to talk to YouTube. The free daily quota is plenty
for personal use (roughly 100 searches a day).

YOUR PRIVACY
yPlayr lives entirely on your own computer. There is no account, no sign-in, no cloud service of ours, and no
analytics, tracking or data collection of any kind. Your favorites, lists, history and settings are plain files
on your Mac, and your API key stays in your Keychain.
The app only talks to the services it needs to play music: YouTube (your searches, using your own API key, and
the official player) and, for lyrics, the free community database LRCLIB, which receives just the song title and
artist. Nothing else leaves your Mac, and nothing is sent to the author.

INSTALL
1. Drag yPlayr onto the Applications folder next to it.
2. Open Applications and double-click yPlayr.
   If macOS says it can't verify the app: Apple menu > System Settings > Privacy & Security,
   scroll to the message about yPlayr and click "Open Anyway" (needed only once).
3. The first time, choose your language (English, Francais, Deutsch, Italiano, Espanol, Portugues, Shqip, Turkce).
   You can change it later with the globe button.

Your favorites, lists and history live in ~/Library/Application Support/YMusic/
Back up with File > Export Library. To uninstall, drag yPlayr from Applications to the Trash.

Enjoy, and have fun!

  /\\_/\\      ~  ~
 ( o.o )  ~
  > ^ <   ~  yPlayr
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
    set the bounds of container window to {200, 100, 992, 656}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 110
    set background picture of opts to (POSIX file "$MNT/.background/bg.png") as alias
    set position of item "yPlayr.app" of container window to {185, 251}
    set position of item "Applications" of container window to {607, 251}
    set position of item "Read me first.txt" of container window to {396, 400}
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
