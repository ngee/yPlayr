# yPlayr for Windows

Windows version of the macOS app, with the same two views (**Studio** and the **Small player**): searches YouTube (your own YouTube Data API v3 key) and plays through
YouTube's official embedded player, shown as a tiny 4 cm x 2 cm picture. Ten pink colours (light, dark or follow Windows), song lengths, repeat off / all / one, artist pages, drag and drop, queue,
favorites and lists, lyrics (LRCLIB), autoplay, sleep timer, mini and rolled-up modes, backup/restore.
Built with Electron; no build step.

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

## Your privacy

yPlayr lives entirely on your own computer. There is no account, no sign-in, no cloud service of ours, and no
analytics, tracking or data collection of any kind. Your favorites, lists, history and settings are plain files on
your machine, and your API key stays in your Keychain (macOS) or is encrypted for your Windows account.

The app only talks to the services it needs to play music: YouTube (your searches, using your own API key, and the
official player) and, for lyrics, the free community database LRCLIB, which receives just the song title and artist.
Nothing else leaves your computer, and nothing is sent to the author.

## The two views (new in 1.2.0)

Switch with the **Studio / Small Player** button at the bottom, or **Ctrl+Alt+1** (Small player) and **Ctrl+Alt+2** (Studio).
The app remembers your choice.

- **Studio:** a resizable window with a sidebar (Home, Search, Library, your lists), pages for Home, search results, lists and
  artists, the queue and lyrics on the right, and the player along the bottom. Drag a song onto a list in the sidebar to add
  it, and drag your lists to put them in your own order.
- **Artist pages:** click an artist name (or right-click a song, then *Go to artist*) for the channel's picture, followers and top songs.
- **Small player:** the original compact window (full, Mini and rolled-up).
- **Also new:** song lengths in all lists, repeat that cycles off / all songs / this song, Light / Dark / System mode,
  and a tabbed Settings window (General, API Key, Backup, Shortcuts) with an update check.

The Mac app's lyrics translator is not part of the Windows version: it relies on Apple's on-device Translation, which has no
Windows equivalent that keeps your lyrics on your PC.

## Feedback and feature requests

Ideas, wishes and bug reports are welcome. Open an issue in the **Issues** tab of this repository and pick
"Feature request" or "Bug report"; a short description of what you would like and why is all it needs.
Please never include your API key in an issue.

## Easiest: the installer (no Node.js needed)

1. Open the **Releases** page of this repository (right-hand side of the main page) and download
   `yPlayr-Setup-<version>.exe`, or the single-file `yPlayr-<version>-portable.exe` if you prefer no installation.
2. Double-click it. Windows SmartScreen may say "unknown publisher" because the app is not signed:
   click **More info -> Run anyway** once.
3. Choose your language, then paste your YouTube API key (see above).

## Run it from source (needs Node.js)

`start.bat` checks whether Node.js is installed. If not, it offers to install the LTS version for you (via winget,
included in Windows 11) or opens the download page.

1. Node.js LTS is needed (once): `start.bat` offers to install it, or get it from https://nodejs.org.
2. Copy this folder to the PC (see "Getting the files").
3. Double-click `start.bat` (first run runs `npm install`), or in a terminal here: `npm install` then `npm start`.
4. Choose your language (English is the default; change it later with the globe button), then paste your YouTube API key (the same key as on the Mac works).

## Build the installer yourself

`npm run dist` (on any machine with Node) creates in `dist\`:

* `yPlayr-Setup-1.0.3.exe`: the full installer (64-bit Intel/AMD and ARM Windows in one file, 8 languages, with an
  about / privacy / API-key page before you install). Double-click, pick the folder if you like, and it adds
  Desktop and Start-menu shortcuts and an uninstaller (Settings -> Apps). No admin rights needed.
  Your library and API key in `%APPDATA%\yPlayr` are kept on uninstall.
* `yPlayr-1.0.3-portable.exe`: a single file that runs without installing.

Both are 64-bit and unsigned, so SmartScreen shows "More info -> Run anyway" once.

## Getting the files

* Zip: `yPlayr-win.zip` (without node_modules). Move it by USB stick, OneDrive, Google Drive, or email to yourself;
  unzip anywhere (e.g. `C:\Users\you\ymusic_win`).
* Git: the folder is part of the repo (`ymusic_win/`). Push the repo to a private GitHub repository and
  `git clone` it on the PC. Never commit the API key (it is never in the source anyway).

## Where things live

| What | Where |
| --- | --- |
| Favorites, lists, history, play counts | `%APPDATA%\yPlayr\library.json` |
| Saved queue and position | `%APPDATA%\yPlayr\queue.json` |
| Theme, autoplay, hidden-video list | `%APPDATA%\yPlayr\settings.json` |
| API key | `%APPDATA%\yPlayr\apikey.bin` (encrypted with Windows DPAPI, readable only by your Windows account) |

The library format is identical to the Mac app: File -> Export Library on one, Import on the other merges
favorites and lists (nothing is deleted).

## Shortcuts

Global: `Ctrl+Alt+P` play/pause, `Ctrl+Alt+Left/Right` previous/next, `Ctrl+Alt+Up/Down` volume. Keyboard media keys work too.
In the window: `Space` play/pause, `Ctrl+,` settings, `Esc` closes menus. Right-click a song for lists; drag rows in the
queue / Favorites / your lists to reorder. The tray icon has play / next / previous.

## Differences from the Mac app

* Dark mode: colour button (bottom left) -> Mode -> Dark. The Mac app stays light only.
* The picture is 4 x 2 cm at standard 96 dpi (Windows cannot report the real screen size).
* Tray icon instead of the menu-bar mini player; the Dock icon swap becomes the taskbar/window icon.
* Remove a song from queue/list with the x button instead of swipe-to-delete.

## Self-test

`npm test` checks library, backup (including Mac backups), lyrics parsing, link parsing and the playability filter. No network.

---

Enjoy, and have fun!

```
  /\_/\      ♪  ♫
 ( o.o )  ♪
  > ^ <   ♫  yPlayr
```
