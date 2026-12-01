# Releasing yPlayr for Windows

## How auto-update works

When a new release is published on GitHub:

1. The app checks for updates silently on every launch.
2. If a newer version exists, a toast appears: **"Update vX.X.X available — click to download"**.
3. The user clicks it — the installer downloads in the background.
4. When ready, a second toast appears: **"Update ready — click to restart and install"**.
5. The user clicks — the app restarts and installs the new version.

No manual steps required from the user.

---

## Release checklist

### 1. Bump the version

Edit `win/package.json` — change `"version"` to the new number (e.g. `1.1.0` → `1.2.0`).

Also update `mac/VERSION` from the Mac if releasing both platforms together.

### 2. Build the installer

```bash
cd win
npm run dist
```

This produces in `win/dist/`:
- `yPlayr-Setup-<version>.exe` — installer (x64 + ARM64)
- `yPlayr-Setup-<version>.exe.blockmap` — required by the auto-updater
- `latest.yml` — required by the auto-updater (it reads this file to learn the newest version)
- `yPlayr-<version>-portable.exe` — portable single file (x64)

### 3. Commit and push

```bash
git add win/package.json win/package-lock.json
git commit -m "win: bump version to 1.2.0"
git push
```

### 4. Create the GitHub Release

```bash
gh release create v1.2.0 \
  "win/dist/yPlayr-Setup-1.2.0.exe#yPlayr-Setup-1.2.0.exe (Installer — x64 + ARM64)" \
  "win/dist/yPlayr-Setup-1.2.0.exe.blockmap#yPlayr-Setup-1.2.0.exe.blockmap" \
  "win/dist/latest.yml" \
  "win/dist/yPlayr-1.2.0-portable.exe#yPlayr-1.2.0-portable.exe (Portable — x64)" \
  --title "yPlayr 1.2.0" \
  --notes "What's new in 1.2.0..."
```

Existing installs pick up the update automatically on next launch.

---

## Version numbering

| Change | Example |
|---|---|
| New features | `1.1.0` → `1.2.0` |
| Bug fixes only | `1.1.0` → `1.1.1` |
| Breaking changes | `1.1.0` → `2.0.0` |

---

## Notes

- `latest.yml` and the `.blockmap` file must always be uploaded — the auto-updater uses it for delta (partial) downloads.
- The release tag must match the version in `package.json` exactly, prefixed with `v` (e.g. `v1.2.0`).
- SmartScreen will warn on first install until the app is code-signed. Users click **More info → Run anyway** once.
- `gh` CLI must be installed and authenticated (`gh auth login`) to create releases from the terminal.
