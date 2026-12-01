# yPlayr

A small personal YouTube music player: it searches with your own YouTube Data API key and plays through
YouTube's official embedded player, shown as a tiny 4 cm x 2 cm picture. Pink and Bosch themes.

| Platform | Folder | Built with | Start here |
| --- | --- | --- | --- |
| macOS 14+ | [`mac/`](mac/) | Swift / SwiftUI | `mac/README.md` (`./build.sh`) |
| Windows 11 | [`win/`](win/) | Electron | `win/README.md` (`start.bat`) |

Both apps are called **yPlayr**, share one version number (`mac/VERSION`), and use the same library backup
format (File -> Export Library on one, Import on the other). The API key is never in the source.

## Languages

English (default), Français, Deutsch, Italiano, Español, Português (Portugal), Shqip, Türkçe. Each app asks once on its
first start and remembers the choice (globe button in the footer to change it). All texts live in `i18n/strings.js`
plus one file per extra language in `i18n/langs/`; run `node i18n/generate.js` after editing them.
