# yPlayr (macOS)

A small personal music player for macOS. It searches YouTube and plays the result through YouTube's
official embedded player, shown as a tiny 4 cm × 2 cm picture in a corner of the screen.
Light mode only, pink or Bosch colours, Winamp-style touches.

## Build and update

Requires Xcode (command-line tools) and macOS 14 or newer.

```
./build.sh          # builds yPlayr.app and replaces ~/Desktop/yPlayr.app (restarts it if it was running)
./build.sh run      # same, and opens it afterwards
./scripts/selftest.sh   # checks library, backup, lyrics parsing and link parsing (no network, temp files)
```

The first time, right-click the app → Open (it is only ad-hoc signed).

## Installers

```
./make-pkg.sh       # yPlayr-<version>-mac.pkg on the Desktop: double-click, click Continue/Install, lands in /Applications
./make-dmg.sh       # yPlayr-<version>-mac.dmg: drag-to-Applications disk image
```
Run `./build.sh` first. Both are unsigned: right-click -> Open the first time.

## Versions (git)

The project is a git repository. `v1.0.0` is the golden master (same source as `GoldenMaster/YMusic-1.0.0/`).
```
git log --oneline            # history
git diff                     # what changed since the last commit
git checkout v1.0.0          # look at the golden master (git checkout main to come back)
git tag -a v1.0.1 -m "..."   # mark the next release
```
Built apps (`yPlayr.app`), `.build/` and `GoldenMaster/` are not tracked. The API key never is.

## YouTube API key

Search needs a free YouTube Data API v3 key (console.cloud.google.com → new project → enable
"YouTube Data API v3" → Credentials → API key). Paste it into the app once (or Settings, ⌘,).
It is stored in the macOS Keychain, never in the source. Free quota: 10,000 units a day;
one search costs about 100 units, playlist loading and playability checks cost 1.

## Where things live

| What | Where |
| --- | --- |
| Source code | this folder (`Sources/YMusic`) |
| Finished app | `yPlayr.app` here, plus a copy on the Desktop |
| Favorites, lists, history, play counts | `~/Library/Application Support/YMusic/library.json` |
| Saved queue and position | `~/Library/Application Support/YMusic/queue.json` |
| API key | macOS Keychain (service `com.slubach.ymusic`) |
| Colour theme, autoplay setting, hidden-video list | the app's preferences (UserDefaults) |

**Back up:** File → Export Library… (or Settings). File → Import Library… merges a backup in and
never deletes anything.

## Features

- Search songs or playlists, or paste a YouTube video / playlist link into the search box
- Unplayable videos (blocked embedding, private, age-restricted, blocked in your country) are hidden;
  songs that fail anyway are remembered and hidden next time
- Queue with drag-to-reorder, shuffle, repeat, **autoplay similar songs** (searches the last artist when the queue ends)
- Favorites (heart), named lists, recently played, **forgotten favorites** (loved, not played for 14 days)
- Search history suggestions, sleep timer (fades out), time-synced lyrics (click a line to jump)
- Three sizes: full window, Mini (video + controls), Roll up (thin strip with a tiny picture)
- Menu-bar mini player; media keys; global shortcuts **⌃⌥⌘P** play/pause, **⌃⌥⌘←/→** previous/next, **⌃⌥⌘↑/↓** volume
- Themes: ten pinks and four Bosch paintings (the Bosch themes also change the Dock icon while the app runs)

Choosing the speaker is done with the normal macOS Sound controls; the app has no speaker picker.

## Things worth knowing

- **Why the player's origin is `https://localhost`:** with `youtube.com` as the origin, YouTube answers every
  video with error 152. Don't change it back.
- **Video size:** YouTube asks embeds to be at least 200×200 px. The player is rendered at 400×200 and scaled down
  visually. It stays visible, because hiding the picture to get audio-only playback is against YouTube's terms.
  In Roll-up mode the picture is very small.
- **Embedding limits:** some label-owned videos can't be embedded and are skipped. Ads can play.
- **Visualizer** is decorative; YouTube doesn't expose real audio data.
- **Lyrics** come from LRCLIB (lrclib.net); only title and artist are sent. Timing can be off on videos with long intros (± buttons).
- **Dark mode** is intentionally "Hell No !!".
- **iPhone:** most code would carry over, but audio from a web embed normally stops when the phone locks.

## Credits

Bosch artwork: details of *The Garden of Earthly Delights* (c. 1500), public domain, via Wikimedia Commons.
Lyrics: LRCLIB.
