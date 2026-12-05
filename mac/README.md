# yPlayr (macOS)

A small personal music player for macOS. It searches YouTube and plays the result through YouTube's
official embedded player, shown as a tiny 4 cm × 2 cm picture. It has two views you can switch between at any
time (menu **View Style**, ⌥⌘1 / ⌥⌘2): the **Studio** window (sidebar, search, lists, queue and lyrics) and the
**Small player** (the original compact window). Light and dark mode, ten pink colours, Winamp-style touches.

## The idea

yPlayr is a small, quiet companion for the music you already love on YouTube. There is no need to open YouTube
in a browser: you search for a song, press play, and let it run from a tiny player in the corner of your screen. Build a queue, keep your favorites, group songs into your own
lists, read the lyrics, set a sleep timer, and roll the window up when you just want the music.

The sound still comes from YouTube's own official embedded player, so nothing is ripped or downloaded and
the artists are credited as usual. yPlayr simply gives you a calmer, tidier way to get there. Your favorites and
lists stay on your own computer.

## What you need: a YouTube API key

To search YouTube, the app needs a free **YouTube Data API v3** key of your own (it is never part of the app
or this repository):

1. Go to [console.cloud.google.com](https://console.cloud.google.com) and create a project.
2. Enable "YouTube Data API v3".
3. Under Credentials, create an API key.
4. Paste it into yPlayr the first time you start it (later: Settings).

The key is stored only on your machine (macOS Keychain / Windows DPAPI). The free daily quota is plenty for
personal use: roughly 100 searches a day.

## Protecting your API key

In the Google Cloud console, open your key → *API restrictions* → **Restrict key** → select only **YouTube Data API v3**.
Then a leaked key can do nothing else. The app sends the key in a request header over HTTPS and keeps it in the macOS
Keychain (this Mac only, never in backups).

## Your privacy

yPlayr lives entirely on your own computer. There is no account, no sign-in, no cloud service of ours, and no
analytics, tracking or data collection of any kind. Your favorites, lists, history and settings are plain files on
your machine, and your API key stays in your Keychain (macOS) or is encrypted for your Windows account.

The app only talks to the services it needs to play music: YouTube (your searches, using your own API key, and the
official player) and, for lyrics, the free community database LRCLIB, which receives just the song title and artist.
The Mac app can also ask GitHub whether a newer version exists. That check runs when you choose
**yPlayr → Check for Updates…**, and, unless you switch it off in Settings → General → Updates, automatically about
once a month. It only reads GitHub's public list of releases: no account, no key, and nothing about you is sent, though
GitHub can see your IP address like any website. The app never downloads or installs anything by itself; the "Download"
button opens the release page in your browser.
Nothing else leaves your computer, and nothing is sent to the author.

Since version 1.3.1 the Mac app runs in the macOS App Sandbox: it can only use its own private folder, the internet,
and files you pick yourself in the Export / Import dialogs, not the rest of your Mac. **Updating from an older version:**
the sandboxed app keeps its data in its own folder, so it starts empty. Before updating, use Settings → Backup → Export in
the old version, then Import in the new one (your API key is found automatically).

## Feedback and feature requests

Ideas, wishes and bug reports are welcome. Open an issue in the **Issues** tab of this repository and pick
"Feature request" or "Bug report"; a short description of what you would like and why is all it needs.
Please never include your API key in an issue.

## Build and update

Requires Xcode (command-line tools) and macOS 14 or newer.

```
./build.sh          # builds yPlayr.app and replaces ~/Desktop/yPlayr.app (restarts it if it was running)
./build.sh run      # same, and opens it afterwards
./scripts/selftest.sh   # checks library, backup, lyrics parsing and link parsing (no network, temp files)
```

The first time, right-click the app → Open (it is only ad-hoc signed).

## Installer

```
./build.sh && ./make-dmg.sh   # yPlayr-<version>-mac.dmg on the Desktop
```
Open the dmg and drag yPlayr onto Applications. It is unsigned: right-click -> Open the first time.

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
- **Two views:** *Studio* (resizable window with sidebar, search field, artwork shelves, song lists, now-playing bar,
  queue and lyrics panel) and the *Small player* (full, Mini and Roll-up sizes). Switch with **View Style** or ⌥⌘1 / ⌥⌘2;
  the app remembers your choice
- **Repeat** cycles off → all songs → this song
- **Artist pages:** click an artist name (or right-click a song → Go to artist) for the channel's picture, followers and top songs
- **Song lengths** in the lists and queue; **drag songs onto a list** in the sidebar, and drag your lists to reorder them
- **Lyrics translation:** for songs that are not in English, a *Translate to English* switch shows an English line under
  each lyric line (Studio; translated on your Mac by Apple's Translation, macOS 15+; nothing is sent to a server)
- **Dark mode:** System, Light or Dark (Settings → General)
- **Update check:** *yPlayr → Check for Updates…* tells you if a newer Mac version exists; a quiet automatic check about once a month (Studio only, on by default, switch it off in Settings → General → Updates) shows a small notice with a Download button
- **Settings:** tabbed window (General, API Key, Backup, Shortcuts), also reachable from the **Settings** menu, the gear button, or ⌘,
- **VoiceOver:** buttons and rows have spoken labels; Playback menu shortcuts: Space play/pause, ⌘←/→ previous/next, ⌘↑/↓ volume,
  ⌥⌘S shuffle, ⌥⌘R repeat, ⌥⌘L lyrics, ⌥⌘Q queue, ⌘F search
- Menu-bar mini player; media keys; global shortcuts **⌃⌥⌘P** play/pause, **⌃⌥⌘←/→** previous/next, **⌃⌥⌘↑/↓** volume
- Themes: ten pink accent colours, light or dark mode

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
- **iPhone:** most code would carry over, but audio from a web embed normally stops when the phone locks.

## Credits

Lyrics: LRCLIB.

---

Enjoy, and have fun!

```
  /\_/\      ♪  ♫
 ( o.o )  ♪
  > ^ <   ♫  yPlayr
```
