#!/bin/zsh
# Builds "yPlayr.app" and refreshes the copy on your Desktop.
# Usage: ./build.sh          build (sandboxed) + update Desktop copy
#        ./build.sh run      ...and open it afterwards
set -e
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
swift build -c release
APP="${APP_NAME:-yPlayr.app}"      # APP_NAME=... builds a differently named copy and skips the Desktop step
rm -rf "$APP" && mkdir -p "$APP"/Contents/MacOS "$APP"/Contents/Resources
cp .build/release/YMusic "$APP"/Contents/MacOS/YMusic
cp -R Resources/* "$APP"/Contents/Resources/
cat > "$APP"/Contents/Info.plist <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.slubach.yplayrslu</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>fr</string><string>de</string><string>it</string><string>es</string><string>pt</string><string>sq</string><string>tr</string></array>
<key>CFBundleName</key><string>yPlayr</string>
<key>CFBundleExecutable</key><string>YMusic</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
# Sign with a stable identity if one exists: the Keychain ties "Always Allow" to the app's code
# signature, and an ad-hoc signature changes on every build (-> password prompt on every launch).
IDENTITY=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -1)
# App Sandbox + hardened runtime (yPlayr.entitlements). NO_SANDBOX=1 builds the old unsandboxed app.
if [ -n "$NO_SANDBOX" ]; then
  codesign --force --sign "${IDENTITY:--}" "$APP"
else
  codesign --force --options runtime --entitlements yPlayr.entitlements --sign "${IDENTITY:--}" "$APP"
fi
echo "Built $APP"

[ -n "$APP_NAME" ] && exit 0
# Refresh the Desktop copy (quit the running app first so it isn't replaced under its feet)
DESK="$HOME/Desktop/yPlayr.app"
WAS_RUNNING=0
pgrep -x YMusic >/dev/null && WAS_RUNNING=1 && killall YMusic && sleep 1
rm -rf "$DESK" && cp -R "$APP" "$DESK"
xattr -cr "$DESK" 2>/dev/null || true      # Desktop adds Finder metadata that breaks the signature check
echo "Updated $DESK"
if [ "$1" = "run" ] || [ $WAS_RUNNING = 1 ]; then open "$DESK"; fi
