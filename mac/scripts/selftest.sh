#!/bin/zsh
# Compiles and runs the logic self-test (no UI, no network, temp files only).
set -e
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)
swiftc -o "$OUT/selftest" \
  Sources/YMusic/Models.swift Sources/YMusic/Lang.swift Sources/YMusic/LibraryStore.swift \
  Sources/YMusic/LyricsAPI.swift Sources/YMusic/YouTubeAPI.swift Sources/YMusic/UpdateCheck.swift \
  -Xfrontend -disable-availability-checking Tests/main.swift 2>&1 | grep -v "warning:" || true
"$OUT/selftest"
