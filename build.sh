#!/bin/zsh
# Builds YMusic.app and refreshes the copy on your Desktop.
# Usage: ./build.sh          build + update Desktop copy
#        ./build.sh run      ...and open it afterwards
set -e
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
swift build -c release
APP=YMusic.app
rm -rf $APP && mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp .build/release/YMusic $APP/Contents/MacOS/YMusic
cp Resources/* $APP/Contents/Resources/
cat > $APP/Contents/Info.plist <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.slubach.ymusic</string>
<key>CFBundleName</key><string>YMusic</string>
<key>CFBundleExecutable</key><string>YMusic</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
codesign --force --sign - $APP
echo "Built $APP"

# Refresh the Desktop copy (quit the running app first so it isn't replaced under its feet)
DESK="$HOME/Desktop/YMusic.app"
WAS_RUNNING=0
pgrep -x YMusic >/dev/null && WAS_RUNNING=1 && killall YMusic && sleep 1
rm -rf "$DESK" && cp -R $APP "$DESK"
xattr -cr "$DESK" 2>/dev/null || true      # Desktop adds Finder metadata that breaks the signature check
echo "Updated $DESK"
if [ "$1" = "run" ] || [ $WAS_RUNNING = 1 ]; then open "$DESK"; fi
