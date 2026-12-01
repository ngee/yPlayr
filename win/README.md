# yPlayr for Windows

Windows port of the macOS version (yPlayr): searches YouTube (your own YouTube Data API v3 key) and plays through
YouTube's official embedded player, shown as a tiny 4 cm x 2 cm picture. Pink / Bosch themes, queue,
favorites and lists, lyrics (LRCLIB), autoplay, sleep timer, mini and rolled-up modes, backup/restore.
Built with Electron; no build step.

## Run it (Windows 11)

1. Install Node.js LTS from https://nodejs.org (once).
2. Copy this folder to the PC (see "Getting the files").
3. Double-click `start.bat` (first run runs `npm install`), or in a terminal here: `npm install` then `npm start`.
4. Choose your language (English is the default; change it later with the globe button), then paste your YouTube API key (the same key as on the Mac works).

## Installer (no Node.js needed on the target PC)

`npm run dist` (on any machine with Node) creates in `dist\`:

* `yPlayr-Setup-1.0.1.exe`: a normal installer. Double-click, pick the folder if you like, and it adds
  Desktop and Start-menu shortcuts and an uninstaller (Settings -> Apps). No admin rights needed.
  Your library and API key in `%APPDATA%\yPlayr` are kept on uninstall.
* `yPlayr-1.0.1-portable.exe`: a single file that runs without installing.

Both are 64-bit Windows and unsigned, so SmartScreen shows "More info -> Run anyway" once.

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
