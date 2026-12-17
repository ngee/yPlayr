# yPlayr

A small personal YouTube music player: it searches with your own YouTube Data API key and plays through
YouTube's official embedded player, shown as a tiny 4 cm x 2 cm picture. Pink themes, light and dark mode.
Both apps have two views you can switch between: **Studio** (a full window with sidebar, search, lists, queue and lyrics)
and the original **Small player**.

## Download

- **macOS 15+:** [yPlayr for macOS 1.4.1 (dmg)](https://github.com/ngee/yPlayr/releases/tag/mac-v1.4.1). Open it and drag yPlayr onto Applications; right-click, Open the first time.
- **Windows 11:** [latest Windows installer](https://github.com/ngee/yPlayr/releases/latest).

## Lyrics and lyrics translator

- **Lyrics:** time-synced lyrics follow the song; click any line to jump there. A sync control (±0.5 s) fixes songs
  with a long intro.
- **Lyrics translator:** for songs that are not in English, a **Translate to English** switch shows an English line
  under every lyric line. English songs don't show the switch. The translation runs on your Mac (Apple's Translation,
  macOS 15 or newer), so the lyrics are not sent to any translation service. The first use of a language may ask macOS
  to download its language pack.

**macOS: Studio view** (library, queue, synced lyrics with the English translator on):

<img src="mac/screenshots/studio.png" alt="yPlayr Studio on macOS: sidebar with library and lists, Home with artwork rows, lyrics panel with English translation" width="760" />

**Windows:**

<img width="300" height="380" alt="yPlayr on Windows" src="https://github.com/user-attachments/assets/a8ee1699-b89e-4b06-a34b-a5e470e50170" />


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
The Mac app can also ask GitHub whether a newer version exists. That check runs when you choose
**yPlayr → Check for Updates…**, and, unless you switch it off in Settings → General → Updates, automatically about
once a month. It only reads GitHub's public list of releases: no account, no key, and nothing about you is sent, though
GitHub can see your IP address like any website. The app never downloads or installs anything by itself; the "Download"
button opens the release page in your browser.
Nothing else leaves your computer, and nothing is sent to the author.

## Install

| Platform | Folder | Built with | Start here |
| --- | --- | --- | --- |
| macOS 15+ | [`mac/`](mac/) | Swift / SwiftUI | `mac/README.md` (`./build.sh`); Studio + Small player views, dark mode, lyrics translation (macOS 15+) |
| Windows 11 | [`win/`](win/) | Electron | Studio + Small player views, dark mode, artist pages; installer from the Releases page (no Node.js needed), or `win/README.md` (`start.bat`) |

Both apps are called **yPlayr**, are versioned separately (`mac/VERSION` is 1.4.1; the Windows version is in `win/package.json`), and use the same library backup
format (File -> Export Library on one, Import on the other). The API key is never in the source.

## Feedback and feature requests

Ideas, wishes and bug reports are welcome. Open an issue in the **Issues** tab of this repository and pick
"Feature request" or "Bug report"; a short description of what you would like and why is all it needs.
Please never include your API key in an issue.

## Languages

English (default), Français, Deutsch, Italiano, Español, Português (Portugal), Shqip, Türkçe. Each app asks once on its
first start and remembers the choice (globe button in the footer to change it). All texts live in `i18n/strings.js`
plus one file per extra language in `i18n/langs/`; run `node i18n/generate.js` after editing them.

## Licence

MIT, see `LICENSE`.

---

Enjoy, and have fun!

```
  /\_/\      ♪  ♫
 ( o.o )  ♪
  > ^ <   ♫  yPlayr
```
