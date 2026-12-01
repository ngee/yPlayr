#!/bin/zsh
# Builds a double-click installer: yPlayr-<version>-mac.pkg (installs yPlayr.app into /Applications)
# Usage: ./make-pkg.sh   (run ./build.sh first; the pkg lands on your Desktop)
set -e
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
APP="yPlayr.app"
[ -d "$APP" ] || { echo "Run ./build.sh first ($APP not found)"; exit 1; }
OUT="$HOME/Desktop/yPlayr-$VERSION-mac.pkg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/root" "$STAGE/res"
ditto --norsrc --noextattr --noqtn "$APP" "$STAGE/root/$APP"

cat > "$STAGE/res/welcome.html" <<HTML
<html><body style="font-family:-apple-system;font-size:13px">
<h2>yPlayr $VERSION</h2>
<p>A small personal YouTube music player.</p>
<p>It will be installed in <b>Applications</b>. Afterwards, open it, choose your language and paste your free
YouTube Data API v3 key (console.cloud.google.com &rarr; enable "YouTube Data API v3" &rarr; Credentials).</p>
<p>Your favorites and lists stay in ~/Library/Application Support/YMusic/ and are kept when you update.</p>
</body></html>
HTML

pkgbuild --root "$STAGE/root" --identifier com.slubach.yplayrslu.pkg --version "$VERSION" \
  --install-location /Applications "$STAGE/app.pkg" >/dev/null
cat > "$STAGE/dist.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>yPlayr</title>
  <welcome file="welcome.html"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <volume-check><allowed-os-versions><os-version min="14.0"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="default"/></choices-outline>
  <choice id="default" title="yPlayr"><pkg-ref id="com.slubach.yplayrslu.pkg"/></choice>
  <pkg-ref id="com.slubach.yplayrslu.pkg" version="$VERSION">app.pkg</pkg-ref>
</installer-gui-script>
XML
rm -f "$OUT"
productbuild --distribution "$STAGE/dist.xml" --resources "$STAGE/res" --package-path "$STAGE" "$OUT" >/dev/null
echo "Created $OUT (unsigned: right-click -> Open the first time)"
