// yPlayr for Windows: the Electron main process.
// - serves the UI from http://localhost (YouTube's embedded player refuses file:// pages, error 153)
// - keeps the YouTube API key encrypted (Windows DPAPI via safeStorage); the UI never sees it
// - global shortcuts, media keys, tray, always-on-top, mini / rolled-up window sizes
const { app, BrowserWindow, ipcMain, globalShortcut, dialog, Menu, Tray, nativeImage, safeStorage, net, screen } = require('electron');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');
const { autoUpdater } = require('electron-updater');
const log = require('electron-log');

// ---------- logging ----------
log.transports.file.level = 'debug';
log.transports.console.level = 'debug';
autoUpdater.logger = log;
log.info('yPlayr starting', { version: app.getVersion(), platform: process.platform, arch: process.arch });
process.on('uncaughtException', err => log.error('uncaughtException', err));
process.on('unhandledRejection', (reason) => log.error('unhandledRejection', reason));

function crc32(buf) {
  let c = 0xFFFFFFFF;
  for (const b of buf) { c ^= b; for (let i = 0; i < 8; i++) c = (c >>> 1) ^ (c & 1 ? 0xEDB88320 : 0); }
  return (c ^ 0xFFFFFFFF) >>> 0;
}
function pngChunk(type, data) {
  const t = Buffer.from(type, 'ascii');
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, crc]);
}
function makePNG(w, h, draw) {
  const px = Buffer.alloc(w * h * 4, 0);
  draw(px, w, h);
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) { raw[y*(1+w*4)] = 0; px.copy(raw, y*(1+w*4)+1, y*w*4, (y+1)*w*4); }
  const idat = zlib.deflateSync(raw);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8]=8; ihdr[9]=6;
  return Buffer.concat([
    Buffer.from([0x89,0x50,0x4E,0x47,0x0D,0x0A,0x1A,0x0A]),
    pngChunk('IHDR', ihdr), pngChunk('IDAT', idat), pngChunk('IEND', Buffer.alloc(0)),
  ]);
}
function toolbarIcon(shape) {
  return nativeImage.createFromBuffer(makePNG(20, 20, (px, w, h) => {
    const set = (x, y) => { if (x>=0&&x<w&&y>=0&&y<h) { const i=(y*w+x)*4; px[i]=px[i+1]=px[i+2]=px[i+3]=255; }};
    if (shape === 'play') {
      for (let y=2; y<=17; y++) { const t=y<=9?(y-2)/7:(17-y)/8; const xr=Math.round(4+t*11); for(let x=4;x<=xr;x++) set(x,y); }
    } else if (shape === 'pause') {
      for (let y=2; y<=17; y++) { for(let x=3;x<=7;x++) set(x,y); for(let x=12;x<=16;x++) set(x,y); }
    } else if (shape === 'prev') {
      for(let y=2;y<=17;y++) { set(2,y); set(3,y); }
      for (let y=2; y<=17; y++) { const t=y<=9?(y-2)/7:(17-y)/8; const xl=Math.round(16-t*9); for(let x=xl;x<=15;x++) set(x,y); }
    } else if (shape === 'next') {
      for(let y=2;y<=17;y++) { set(16,y); set(17,y); }
      for (let y=2; y<=17; y++) { const t=y<=9?(y-2)/7:(17-y)/8; const xr=Math.round(4+t*9); for(let x=4;x<=xr;x++) set(x,y); }
    }
  }));
}
function updateThumbar(isPlaying) {
  if (!win) return;
  win.setThumbarButtons([
    { tooltip: 'Previous', icon: toolbarIcon('prev'), click: () => send('prev') },
    { tooltip: isPlaying ? 'Pause' : 'Play', icon: toolbarIcon(isPlaying ? 'pause' : 'play'), click: () => send('toggle') },
    { tooltip: 'Next', icon: toolbarIcon('next'), click: () => send('next') },
  ]);
}

app.setName("yPlayr");
if (!app.requestSingleInstanceLock()) { app.quit(); }

const DATA = app.getPath('userData');            // %APPDATA%\yPlayr
const FILES = { library: 'library.json', queue: 'queue.json', settings: 'settings.json', durations: 'durations.json' };
const WIDTH = { full: 480, mini: 480, shade: 340 };
const FULL_HEIGHT = 580;
const STUDIO = { w: 1100, h: 720, minW: 900, minH: 600 };     // the Studio view is a normal, resizable window

let win = null, tray = null, server = null, port = 0, mode = 'full', playing = false, title = '';

// ---------- tiny static file server ----------
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml' };

const CSP = [
  "default-src 'self'",
  "script-src 'self' https://www.youtube.com",
  "frame-src https://www.youtube.com",
  "img-src 'self' https://*.ytimg.com https://*.ggpht.com https://*.googleusercontent.com",
  "style-src 'self' 'unsafe-inline'",
  "connect-src https://www.googleapis.com https://lrclib.net",
].join('; ');

function startServer() {
  return new Promise(resolve => {
    server = http.createServer((req, res) => {
      let p;
      try { p = decodeURIComponent(new URL(req.url, 'http://x').pathname); } catch { res.writeHead(400).end(); return; }
      if (p.includes('\0')) { res.writeHead(400).end(); return; }
      if (p === '/') p = '/index.html';
      const base = p.startsWith('/assets/') ? __dirname : path.join(__dirname, 'renderer');
      const file = path.normalize(path.join(base, p));
      if (!file.startsWith(base + path.sep)) { res.writeHead(403).end(); return; }
      fs.readFile(file, (err, buf) => {
        if (err) { res.writeHead(404).end('not found'); return; }
        const headers = { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream',
          'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY',
          'Content-Security-Policy': CSP };
        res.writeHead(200, headers).end(buf);
      });
    });
    server.listen(0, '127.0.0.1', () => { port = server.address().port; resolve(); });
  });
}

// ---------- storage ----------
function writeAtomic(file, text) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, text);
  fs.renameSync(tmp, file);
}
const isStore = name => typeof name === 'string' && Object.prototype.hasOwnProperty.call(FILES, name);
ipcMain.on('store:load', (e, name) => {
  if (!isStore(name)) { e.returnValue = null; return; }
  try { e.returnValue = fs.readFileSync(path.join(DATA, FILES[name]), 'utf8'); } catch { e.returnValue = null; }
});
ipcMain.handle('store:save', (_e, name, text) => {
  if (!isStore(name) || typeof text !== 'string') return false;
  try { writeAtomic(path.join(DATA, FILES[name]), text); return true; } catch { return false; }
});
ipcMain.on('info', e => {
  e.returnValue = { region: (app.getLocaleCountryCode && app.getLocaleCountryCode()) || 'US', dataDir: DATA, version: app.getVersion() };
});
ipcMain.handle('display:scale', () => screen.getPrimaryDisplay().scaleFactor);

// ---------- API key ----------
const KEY_FILE = path.join(DATA, 'apikey.bin');
async function readKey() {
  let buf;
  try { buf = fs.readFileSync(KEY_FILE); } catch { return ''; }
  try {
    if (await safeStorage.isAsyncEncryptionAvailable()) {
      const r = await safeStorage.decryptStringAsync(buf);      // resolves to { result, shouldReEncrypt }
      const k = String((r && r.result) != null ? r.result : '').trim();
      if (k) return k;
    }
  } catch {}
  const plain = buf.toString('utf8').trim();                    // keys saved unencrypted when encryption was unavailable
  return /^[A-Za-z0-9_-]{20,80}$/.test(plain) ? plain : '';
}
ipcMain.handle('key:has', async () => !!(await readKey()));
ipcMain.handle('key:set', async (_e, k) => {
  k = String(k || '').trim();
  if (!k) return false;
  fs.mkdirSync(DATA, { recursive: true });
  const enc = await safeStorage.isAsyncEncryptionAvailable() ? await safeStorage.encryptStringAsync(k) : Buffer.from(k, 'utf8');
  fs.writeFileSync(KEY_FILE, enc);
  return (await readKey()) === k;                               // only report success if it reads back
});
ipcMain.handle('key:clear', () => { try { fs.unlinkSync(KEY_FILE); } catch {} return true; });

// ---------- network (YouTube Data API v3 and LRCLIB lyrics) ----------
async function getJson(url, headers) {
  try {
    const r = await net.fetch(url, { headers });
    let json = null; try { json = await r.json(); } catch {}
    return { status: r.status, json };
  } catch (e) { return { status: 0, json: null, error: String(e.message || e) }; }
}
const YT_ENDPOINTS = new Set(['search', 'videos', 'playlistItems', 'channels']);   // the only YouTube calls the app makes
ipcMain.handle('yt:get', async (_e, p, params) => {
  if (!YT_ENDPOINTS.has(p)) return { status: 0, error: 'blocked' };
  const key = await readKey();
  if (!key) return { status: 0, error: 'nokey' };
  const u = new URL('https://www.googleapis.com/youtube/v3/' + p);
  for (const [k, v] of Object.entries(params || {})) if (k !== 'key') u.searchParams.set(k, String(v));
  u.searchParams.set('key', key);
  return getJson(u.toString());
});
ipcMain.handle('http:json', (_e, url, params) => {
  const u = new URL(url);
  if (u.hostname !== 'lrclib.net') return { status: 0, error: 'blocked' };      // only the lyrics service
  for (const [k, v] of Object.entries(params || {})) u.searchParams.set(k, v);
  return getJson(u.toString(), { 'User-Agent': 'yPlayr/1.0 (personal music player)' });
});

// ---------- window ----------
function iconPath() { return path.join(__dirname, 'assets', 'icon.png'); }

function readSettings() { try { return JSON.parse(fs.readFileSync(path.join(DATA, FILES.settings), 'utf8')) || {}; } catch { return {}; } }
const startsStudio = () => readSettings().view === 'studio';
function startsDark() {
  try { return !!JSON.parse(fs.readFileSync(path.join(DATA, FILES.settings), 'utf8')).dark; } catch { return false; }
}

function createWindow() {
  const studio = startsStudio(); if (studio) mode = 'studio';
  win = new BrowserWindow({
    width: studio ? STUDIO.w : WIDTH.full, height: studio ? STUDIO.h : FULL_HEIGHT, useContentSize: true,
    resizable: studio, maximizable: studio, fullscreenable: false, minWidth: studio ? STUDIO.minW : undefined, minHeight: studio ? STUDIO.minH : undefined,
    autoHideMenuBar: true, title: "yPlayr", backgroundColor: startsDark() ? '#1b1b1f' : '#ffffff', icon: iconPath(),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false,
      sandbox: true, autoplayPolicy: 'no-user-gesture-required', backgroundThrottling: false },
  });
  win.loadURL('http://localhost:' + port + '/');
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  const here = 'http://localhost:' + port + '/';
  win.webContents.on('will-navigate', (e, url) => { if (!url.startsWith(here)) e.preventDefault(); });
  win.webContents.on('will-redirect', (e, url) => { if (!url.startsWith(here)) e.preventDefault(); });
  win.on('closed', () => { win = null; });
}

function resize(m, h) {
  if (!win) return;
  const wasStudio = mode === 'studio';
  mode = m;
  if (m === 'studio') {
    win.setResizable(true); win.setMaximizable(true); win.setMinimumSize(STUDIO.minW, STUDIO.minH);
    if (!wasStudio) win.setContentSize(STUDIO.w, STUDIO.h);
    return;
  }
  if (wasStudio) { if (win.isMaximized()) win.unmaximize(); win.setMinimumSize(0, 0); win.setMaximizable(false); }
  const height = m === 'full' ? FULL_HEIGHT : Math.max(40, Math.min(Math.round(h || 140), FULL_HEIGHT));
  win.setResizable(true);
  win.setContentSize(WIDTH[m], height);
  win.setResizable(false);
}
ipcMain.handle('win:mode', (_e, m, h) => {
  if (!['full', 'mini', 'shade', 'studio'].includes(m)) return;
  resize(m, Number.isFinite(h) ? h : undefined);
});
ipcMain.handle('win:pin', (_e, on) => { if (win) win.setAlwaysOnTop(!!on, 'floating'); });

// ---------- files (export / import a backup) ----------
ipcMain.handle('file:export', async (_e, name, text) => {
  const r = await dialog.showSaveDialog(win, { title: 'Save a backup of your favorites, lists and history',
    defaultPath: name, filters: [{ name: 'JSON', extensions: ['json'] }] });
  if (r.canceled || !r.filePath) return null;
  fs.writeFileSync(r.filePath, text);
  return path.basename(r.filePath);
});
ipcMain.handle('file:import', async () => {
  const r = await dialog.showOpenDialog(win, { title: 'Choose a yPlayr backup file (it is added to what you have; nothing is deleted)',
    properties: ['openFile'], filters: [{ name: 'JSON', extensions: ['json'] }] });
  if (r.canceled || !r.filePaths[0]) return null;
  if (fs.statSync(r.filePaths[0]).size > 20 * 1024 * 1024) throw new Error('Backup file is too large.');   // a real backup is a few hundred KB
  return fs.readFileSync(r.filePaths[0], 'utf8');
});

// ---------- commands: menu, tray, shortcuts, media keys ----------
const send = name => { if (win) win.webContents.send('cmd', name); };

let LB = { file: 'File', exportLib: 'Export Library…', importLib: 'Import Library…', settings: 'Settings…', quit: 'Quit', playback: 'Playback',
  toggle: 'Play / Pause', next: 'Next', prev: 'Previous', show: 'Show yPlayr', play: 'Play', pause: 'Pause' };   // replaced by the UI language once it loads
ipcMain.on('labels', (_e, l) => {
  if (!l || typeof l !== 'object') return;
  for (const k of Object.keys(LB)) if (typeof l[k] === 'string') LB[k] = l[k].slice(0, 100);   // known keys only, strings only
  buildMenu(); refreshTray();
});
function buildMenu() {
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { label: LB.file, submenu: [
      { label: LB.exportLib, click: () => send('export') },
      { label: LB.importLib, click: () => send('import') },
      { label: LB.settings, accelerator: 'Ctrl+,', click: () => send('settings') },
      { type: 'separator' },
      { label: LB.quit, accelerator: 'Ctrl+Q', click: () => app.quit() } ] },
    { label: LB.playback, submenu: [
      { label: LB.toggle, accelerator: 'Ctrl+Alt+P', click: () => send('toggle') },
      { label: LB.next, accelerator: 'Ctrl+Alt+Right', click: () => send('next') },
      { label: LB.prev, accelerator: 'Ctrl+Alt+Left', click: () => send('prev') } ] },
  ]));
}

function buildTray() {
  const icon = nativeImage.createFromPath(iconPath()).resize({ width: 16, height: 16 });
  tray = new Tray(icon);
  tray.setToolTip('yPlayr');
  const show = () => { if (!win) createWindow(); else { if (win.isMinimized()) win.restore(); win.show(); win.focus(); } };
  tray.on('click', show);
  refreshTray = () => {
    tray.setToolTip(title ? (playing ? '▶ ' : '⏸ ') + title : 'yPlayr');
    tray.setContextMenu(Menu.buildFromTemplate([
      { label: playing ? LB.pause : LB.play, click: () => send('toggle') },
      { label: LB.next, click: () => send('next') },
      { label: LB.prev, click: () => send('prev') },
      { type: 'separator' },
      { label: LB.show, click: show },
      { label: LB.quit, click: () => app.quit() } ]));
  };
  refreshTray();
}
let refreshTray = () => {};
ipcMain.on('player:state', (_e, p, t) => { playing = !!p; title = String(t || '').slice(0, 200); refreshTray(); updateThumbar(playing); });

function registerShortcuts() {
  const map = {
    'MediaPlayPause': 'toggle', 'MediaNextTrack': 'next', 'MediaPreviousTrack': 'prev',
    'Control+Alt+P': 'toggle', 'Control+Alt+Right': 'next', 'Control+Alt+Left': 'prev',
    'Control+Alt+Up': 'volup', 'Control+Alt+Down': 'voldown',
  };
  for (const [acc, cmd] of Object.entries(map)) { try { globalShortcut.register(acc, () => send(cmd)); } catch {} }
  try {
    globalShortcut.register('Control+Alt+Y', () => {
      if (!win) return;
      if (win.isVisible() && win.isFocused()) win.hide();
      else { if (win.isMinimized()) win.restore(); win.show(); win.focus(); }
    });
  } catch {}
}

app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.whenReady().then(async () => {
  await startServer();
  buildMenu(); createWindow(); buildTray(); registerShortcuts();
  updateThumbar(false);
  autoUpdater.autoDownload = false;
  if (readSettings().autoUpdateCheck !== false) autoUpdater.checkForUpdates().catch(() => {});
  autoUpdater.on('update-available', info => {
    if (win) win.webContents.send('update:available', info.version);
  });
  autoUpdater.on('update-downloaded', () => {
    if (win) win.webContents.send('update:ready');
  });
});
// "Check for Updates…" in Settings: 'available' (with the version), 'none', or 'error'
ipcMain.handle('update:check', async () => {
  try { const r = await autoUpdater.checkForUpdates(); const v = r && r.updateInfo && r.updateInfo.version;
    return v && v !== app.getVersion() && r.isUpdateAvailable ? { status: 'available', version: v } : { status: 'none', version: app.getVersion() }; }
  catch { return { status: 'error' }; }
});
ipcMain.handle('update:download', () => autoUpdater.downloadUpdate());
ipcMain.handle('update:install', () => autoUpdater.quitAndInstall());
app.on('will-quit', () => { globalShortcut.unregisterAll(); if (server) server.close(); });
app.on('window-all-closed', () => app.quit());
