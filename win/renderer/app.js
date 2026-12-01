'use strict';
// yPlayr for Windows: UI and player. Port of the macOS SwiftUI app.
const { Library, parseLink, splitTitle, parseLRC, makeYouTube, uuid } = window.Core;
const host = window.ymusic;
// ---------- language ----------
const LANG_CODES = window.LANGS.map(l => l[0]);
function detectLang(saved) {
  return LANG_CODES.includes(saved) ? saved : 'en';      // English unless the user chose another language
}
let curLang = 'en';
/** T('Queue (%lld)', 3): the English text is the key; %@ / %lld are filled in order. */
const T = (key, ...args) => {
  const s = (window.I18N[curLang] && window.I18N[curLang][key]) || key; let i = 0;
  return s.replace(/%lld|%@/g, () => args[i++]);
};
const $ = id => document.getElementById(id);
const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

// ---------- icons (Material-style paths) ----------
const IC = {
  play: 'M8 5v14l11-7z', pause: 'M6 19h4V5H6v14zm8-14v14h4V5h-4z',
  prev: 'M6 6h2v12H6zm3.5 6l8.5 6V6z', next: 'M6 18l8.5-6L6 6v12zM16 6v12h2V6h-2z',
  shuffle: 'M10.59 9.17L5.41 4 4 5.41l5.17 5.17 1.42-1.41zM14.5 4l2.04 2.04L4 18.59 5.41 20 17.96 7.46 20 9.5V4h-5.5zm.33 9.41l-1.41 1.41 3.13 3.13L14.5 20H20v-5.5l-2.04 2.04-3.13-3.13z',
  repeat: 'M7 7h10v3l4-4-4-4v3H5v6h2V7zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2v4z',
  heart: 'M16.5 3c-1.74 0-3.41.81-4.5 2.09C10.91 3.81 9.24 3 7.5 3 4.42 3 2 5.42 2 8.5c0 3.78 3.4 6.86 8.55 11.54L12 21.35l1.45-1.32C18.6 15.36 22 12.28 22 8.5 22 5.42 19.58 3 16.5 3zm-4.4 15.55l-.1.1-.1-.1C7.14 14.24 4 11.39 4 8.5 4 6.5 5.5 5 7.5 5c1.54 0 3.04.99 3.57 2.36h1.87C13.46 5.99 14.96 5 16.5 5c2 0 3.5 1.5 3.5 3.5 0 2.89-3.14 5.74-7.9 10.05z',
  heartOn: 'M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z',
  dots: 'M6 10c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm12 0c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm-6 0c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z',
  search: 'M15.5 14h-.79l-.28-.27A6.471 6.471 0 0016 9.5 6.5 6.5 0 109.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z',
  pin: 'M16 9V4h1c.55 0 1-.45 1-1s-.45-1-1-1H7c-.55 0-1 .45-1 1s.45 1 1 1h1v5c0 1.66-1.34 3-3 3v2h5.97v7l1 1 1-1v-7H19v-2c-1.66 0-3-1.34-3-3z',
  globe: 'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm6.93 6h-2.95a15.65 15.65 0 00-1.38-3.56A8.03 8.03 0 0118.93 8zM12 4.04c.83 1.2 1.48 2.53 1.91 3.96h-3.82c.43-1.43 1.08-2.76 1.91-3.96zM4.26 14C4.1 13.36 4 12.69 4 12s.1-1.36.26-2h3.38c-.08.66-.14 1.32-.14 2s.06 1.34.14 2H4.26zm.82 2h2.95c.32 1.25.78 2.45 1.38 3.56A7.987 7.987 0 015.08 16zm2.95-8H5.08a7.987 7.987 0 014.33-3.56A15.65 15.65 0 008.03 8zM12 19.96c-.83-1.2-1.48-2.53-1.91-3.96h3.82c-.43 1.43-1.08 2.76-1.91 3.96zM14.34 14H9.66c-.09-.66-.16-1.32-.16-2s.07-1.35.16-2h4.68c.09.65.16 1.32.16 2s-.07 1.34-.16 2zm.25 5.56c.6-1.11 1.06-2.31 1.38-3.56h2.95a8.03 8.03 0 01-4.33 3.56zM16.36 14c.08-.66.14-1.32.14-2s-.06-1.34-.14-2h3.38c.16.64.26 1.31.26 2s-.1 1.36-.26 2h-3.38z',
  stop: 'M6 6h12v12H6z',
  moon: 'M9 2c-1.05 0-2.05.16-3 .46 4.06 1.27 7 5.06 7 9.54 0 4.48-2.94 8.27-7 9.54.95.3 1.95.46 3 .46 5.52 0 10-4.48 10-10S14.52 2 9 2z',
  trash: 'M6 19c0 1.1.9 2 2 2h8c1.1 0 2-.9 2-2V7H6v12zM19 4h-3.5l-1-1h-5l-1 1H5v2h14V4z',
  queueAdd: 'M14 10H2v2h12v-2zm0-4H2v2h12V6zm4 8v-4h-2v4h-4v2h4v4h2v-4h4v-2h-4zM2 16h8v-2H2v2z',
  back: 'M15.41 7.41L14 6l-6 6 6 6 1.41-1.41L10.83 12z',
  expand: 'M21 11V3h-8l3.29 3.29-10 10L3 13v8h8l-3.29-3.29 10-10z',
  rollup: 'M12 8l-6 6 1.41 1.41L12 10.83l4.59 4.58L18 14z',
  compress: 'M7.41 18.59L8.83 20 12 16.83 15.17 20l1.41-1.41L12 14l-4.59 4.59zm9.18-13.18L15.17 4 12 7.17 8.83 4 7.41 5.41 12 10l4.59-4.59z',
  volume: 'M3 9v6h4l5 5V4L7 9H3zm13.5 3A4.5 4.5 0 0014 7.97v8.05c1.48-.73 2.5-2.25 2.5-4.02z',
  hourglass: 'M6 2v6h.01L6 8.01 10 12l-4 4 .01.01H6V22h12v-5.99h-.01L18 16l-4-4 4-3.99-.01-.01H18V2H6z',
  clock: 'M13 3a9 9 0 00-9 9H1l3.89 3.89.07.14L9 12H6c0-3.87 3.13-7 7-7s7 3.13 7 7-3.13 7-7 7c-1.93 0-3.68-.79-4.94-2.06l-1.42 1.42A8.954 8.954 0 0013 21a9 9 0 000-18zm-1 5v5l4.28 2.54.72-1.21-3.5-2.08V8H12z',
  playlist: 'M15 6H3v2h12V6zm0 4H3v2h12v-2zM3 16h8v-2H3v2zM17 6v8.18c-.31-.11-.65-.18-1-.18-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3V8h3V6h-5z',
  add: 'M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z',
  save: 'M17 3H5c-1.11 0-2 .9-2 2v14c0 1.1.89 2 2 2h14c1.1 0 2-.9 2-2V7l-4-4zm-5 16c-1.66 0-3-1.34-3-3s1.34-3 3-3 3 1.34 3 3-1.34 3-3 3zm3-10H5V5h10v4z',
  eq: 'M10 20h4V4h-4v16zm-6 0h4v-8H4v8zM16 9v11h4V9h-4z',
  close: 'M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z',
  minus: 'M19 13H5v-2h14v2z', palette: 'M12 3a9 9 0 000 18c1.1 0 2-.9 2-2 0-.5-.2-1-.5-1.3-.3-.4-.5-.8-.5-1.3 0-1.1.9-2 2-2h2.4c2.8 0 5-2.2 5-5C22.4 6.6 17.7 3 12 3z',
};
const svg = (n, extra = '') => `<svg viewBox="0 0 24 24" ${extra}><path d="${IC[n]}"/></svg>`;

// ---------- settings, themes ----------
const SHADES = [
  ['Blush', 0xF8BBD0], ['Cotton Candy', 0xFFA6C9], ['Petal', 0xF48FB1], ['Bubblegum', 0xFF80AB], ['Flamingo', 0xF06292],
  ['Rose', 0xEC407A], ['Hot Pink', 0xE91E63], ['Raspberry', 0xD81B60], ['Magenta Rose', 0xC2185B], ['Deep Fuchsia', 0xAD1457],
  ['Prince of Hell', 0x3F6FA8, 'bosch-prince', 'icon-prince'], ['Pot Helmet', 0x6B6B4A, 'bosch-music', 'icon-music'],
  ['Ochre Pot', 0xC9962F, 'bosch-ear', 'icon-ear'], ['Hell Rust', 0x9C4A22, 'bosch-city', 'icon-city'],
].map(([name, hex, art, icon]) => ({ name, hex, art, icon }));
const PINKS = 10;
const hex = h => '#' + h.toString(16).padStart(6, '0');
const parse = (s, d) => { try { return s ? JSON.parse(s) : d; } catch { return d; } };

const settings = Object.assign({ themeIndex: 5, dark: false, autoplay: true, blocked: [], lang: null }, parse(host.load('settings'), {}));
curLang = detectLang(settings.lang);
const saveSettings = () => host.save('settings', JSON.stringify(settings));
const blocked = () => settings.blocked;

function applyTheme() {
  if (!SHADES[settings.themeIndex]) settings.themeIndex = 5;
  const s = SHADES[settings.themeIndex];
  document.documentElement.dataset.theme = settings.dark ? 'dark' : 'light';
  const r = document.documentElement.style;
  r.setProperty('--accent', hex(s.hex));
  r.setProperty('--accent-rgb', [(s.hex >> 16) & 255, (s.hex >> 8) & 255, s.hex & 255].join(','));
  const bg = $('bg');
  bg.classList.toggle('bosch', !!s.art);
  bg.style.setProperty('--art', s.art ? `url(/assets/${s.art}.jpg)` : 'none');
  host.setIcon(s.icon || 'icon-prince');
}

// ---------- library ----------
let saveLibTimer = null;
const library = new Library(parse(host.load('library'), null), () => {
  clearTimeout(saveLibTimer);
  saveLibTimer = setTimeout(() => host.save('library', JSON.stringify(library.toDisk())), 300);
});

// ---------- YouTube API ----------
class ApiError extends Error {}
async function ytCall(path, params) {
  const r = await host.yt(path, params);
  if (r.error) throw new ApiError(r.error === 'nokey' ? T('Add your YouTube API key first.') : r.error);
  if (r.json && r.json.error) throw new ApiError(r.json.error.message || 'YouTube error');
  if (r.status !== 200 || !r.json) throw new ApiError(T('YouTube request failed (HTTP %lld).', r.status));
  return r.json;
}
const API = makeYouTube(ytCall, { region: () => host.info.region, blocked });

// ---------- lyrics ----------
const lyricCache = new Map(), lyricMissing = new Set();
async function lrc(path, params) {
  const r = await host.json('https://lrclib.net/api/' + path, params);
  return r.status === 200 ? r.json : null;
}
function lyricsFrom(h) {
  if (!h || h.instrumental) return null;
  const synced = h.syncedLyrics ? parseLRC(h.syncedLyrics) : [];
  const plain = (h.plainLyrics || '').trim();
  return (synced.length || plain) ? { plain, synced } : null;
}
async function fetchLyrics(t) {
  const [artist, title] = splitTitle(t);
  if (artist) { const l = lyricsFrom(await lrc('get', { artist_name: artist, track_name: title })); if (l) return l; }
  const hits = await lrc('search', { q: [artist, title].filter(Boolean).join(' ') });
  for (const h of Array.isArray(hits) ? hits : []) { const l = lyricsFrom(h); if (l) return l; }
  return null;
}

// ---------- state ----------
const S = { tab: 0, query: '', results: [], hidden: 0, error: null, searching: false,
  openList: null, mode: 'full', pinned: false, hasKey: false, suggestOpen: false, lyrics: null, lyricsFor: null, lyricsLoading: false, lyricOffset: 0, lyricIdx: -1 };

const P = {
  queue: [], index: null, isPlaying: false, shuffle: false, repeatAll: false, volume: 80, position: 0, duration: 0,
  autoplay: settings.autoplay, message: null, loadedID: null, resumeAt: null, ready: false, failures: 0, endedFor: null,
  lastReported: null, filling: false, seeking: false, restoring: true, sleepEndsAt: null, sleepAfterSong: false, sleepTimer: null,
  player: null, pendingLoad: false,
};
const withUid = t => ({ ...t, uid: uuid() });
const current = () => (P.index != null && P.queue[P.index]) || null;

// ---------- persistence of the queue ----------
let lastQSave = 0, qSaveTimer = null;
function saveQueue(force) {
  if (P.restoring) return;
  if (!force && Date.now() - lastQSave < 5000) { clearTimeout(qSaveTimer); qSaveTimer = setTimeout(() => saveQueue(true), 5000); return; }
  lastQSave = Date.now();
  host.save('queue', JSON.stringify({ queue: P.queue.map(({ uid, ...t }) => t), index: P.index, position: P.position, duration: P.duration,
    shuffle: P.shuffle, repeatAll: P.repeatAll, volume: P.volume }));
}
window.addEventListener('beforeunload', () => saveQueue(true));
function restoreQueue() {
  const s = parse(host.load('queue'), null);
  if (s && Array.isArray(s.queue)) {
    P.queue = s.queue.map(withUid);
    P.index = (s.index != null && P.queue[s.index]) ? s.index : null;
    P.shuffle = !!s.shuffle; P.repeatAll = !!s.repeatAll; P.volume = s.volume != null ? s.volume : 80;
    if (P.index != null) { P.position = s.position || 0; P.duration = s.duration || 0; P.resumeAt = P.position > 1 ? P.position : null; }
  }
  P.restoring = false;
}

// ---------- the YouTube player ----------
window.onYouTubeIframeAPIReady = () => {
  P.player = new YT_.Player('p', {
    width: 400, height: 200,
    playerVars: { playsinline: 1, controls: 0, rel: 0, fs: 0, disablekb: 1, iv_load_policy: 3, origin: location.origin },
    events: { onReady: () => { P.ready = true; P.player.setVolume(P.volume); if (P.pendingLoad) { P.pendingLoad = false; loadCurrent(); } },
      onStateChange: e => onState(e.data, vid()), onError: e => onError(e.data, vid()) },
  });
};
const YT_ = { get Player() { return window.YT.Player; } };
const vid = () => { try { return P.player.getVideoData().video_id; } catch { return ''; } };

function loadCurrent() {
  const t = current(); if (!t) return;
  P.message = null; P.endedFor = null; P.position = 0; P.duration = 0;
  if (!P.ready) { P.pendingLoad = true; paintNow(); return; }
  const start = P.resumeAt || 0; P.resumeAt = null;
  if (start) P.position = start;
  P.player.loadVideoById({ videoId: t.id, startSeconds: start });
  P.loadedID = t.id;
  document.title = t.title + ' – yPlayr';
  paintNow(); renderPane(true); showNote();
}

function onState(v, id) {
  const cur = current();
  if (id && cur && id !== cur.id) return;        // late event of a song that is no longer current
  if (v === 1) {
    P.isPlaying = true; P.failures = 0; P.retriedFor = null;
    if (cur && P.lastReported !== cur.uid) { P.lastReported = cur.uid; library.recordPlayed(cur); }
  } else if (v === 2) P.isPlaying = false;
  else if (v === 0) {
    P.isPlaying = false;
    if (P.sleepAfterSong) { P.sleepAfterSong = false; paintSleep(); }
    else if (P.endedFor !== (cur && cur.id)) { P.endedFor = cur && cur.id; next(); }
  } else return;
  paintNow();
}
function onError(code, id) {
  const cur = current();
  if (id && cur && id !== cur.id) return;
  // Error 2 (invalid parameter) / 5 (player hiccup) are usually temporary: reload the song once, silently.
  if ((code === 2 || code === 5) && cur && P.retriedFor !== cur.id) {
    P.retriedFor = cur.id;
    setTimeout(() => { if (current() && current().id === cur.id && P.ready) P.player.loadVideoById(cur.id); }, 1000);
    return;
  }
  if ([100, 101, 150].includes(code) && cur && !settings.blocked.includes(cur.id)) { settings.blocked.push(cur.id); saveSettings(); }
  P.isPlaying = false;
  P.message = T("Can't play “%@” (YouTube error %lld).", cur ? cur.title : T('track'), code);
  if ([100, 101, 150].includes(code) && P.failures < 3) { P.failures++; next(); }
  else if (P.failures >= 3) P.message = T('Several tracks in a row failed (error %lld). Stopped.', code);
  paintNow(); showNote();
}

// ---------- queue control ----------
function play(tracks, i) { P.queue = tracks.map(withUid); P.index = i; loadCurrent(); queueChanged(); }
function enqueue(t) {
  P.queue.push(withUid(t));
  if (P.index == null) { P.index = P.queue.length - 1; loadCurrent(); }
  queueChanged();
}
function playQueueAt(i) { P.index = i; loadCurrent(); queueChanged(); }
function moveQueue(from, to) {
  const uid = current() && current().uid;
  const [x] = P.queue.splice(from, 1); P.queue.splice(to, 0, x);
  P.index = P.queue.findIndex(t => t.uid === uid); if (P.index < 0) P.index = null;
  queueChanged();
}
function removeFromQueue(i) {
  const uid = current() && current().uid;
  if (P.queue[i] && P.queue[i].uid === uid) return;      // never delete the playing song
  P.queue.splice(i, 1);
  P.index = P.queue.findIndex(t => t.uid === uid); if (P.index < 0) P.index = null;
  queueChanged();
}
function queueChanged() { saveQueue(); $('tabQueue').textContent = T('Queue (%lld)', P.queue.length); $('saveQueue').hidden = !P.queue.length; if (S.tab === 1 || S.tab === 2) renderPane(true); paintNow(); }

function next() {
  if (!P.queue.length) return;
  if (P.shuffle) P.index = Math.floor(Math.random() * P.queue.length);
  else if (P.index != null && P.index + 1 < P.queue.length) P.index++;
  else if (P.repeatAll) P.index = 0;
  else if (P.autoplay) { refill(); return; }
  else { P.isPlaying = false; paintNow(); return; }
  loadCurrent(); queueChanged();
}
async function refill() {
  const last = current(); if (!last || P.filling) return;
  P.filling = true;
  let more = [];
  try {
    const [artist, title] = splitTitle(last);
    const r = await API.search(artist || title);
    const seen = new Set(P.queue.map(t => t.id)); library.recent.slice(0, 30).forEach(t => seen.add(t.id));
    more = r.tracks.filter(t => !seen.has(t.id)).slice(0, 8);
  } catch { more = []; }
  P.filling = false;
  if (!more.length) { P.isPlaying = false; paintNow(); return; }
  const start = P.queue.length;
  P.queue.push(...more.map(withUid)); P.index = start;
  loadCurrent(); queueChanged(); toast(T('Autoplay: %lld similar songs added', more.length));
}
function previous() {
  if (P.position > 3) { seekTo(0); return; }
  if (P.index != null && P.index > 0) { P.index--; loadCurrent(); queueChanged(); }
}
function togglePlay() {
  const t = current(); if (!t) return;
  if (P.loadedID !== t.id) { loadCurrent(); return; }      // restored song: load it now
  if (!P.ready) return;
  P.isPlaying ? P.player.pauseVideo() : P.player.playVideo();
}
/** Stops playback and rewinds: the next Play starts the current song again from the beginning. */
function stop() {
  if (!current()) return;
  if (P.ready) P.player.stopVideo();
  P.isPlaying = false; P.loadedID = null; P.resumeAt = null; P.position = 0;
  saveQueue(true); paintNow(); paintTime();
}
function seekTo(s) {
  const t = current();
  if (t && P.loadedID !== t.id) { P.resumeAt = s; loadCurrent(); return; }
  P.position = s;
  if (P.ready) P.player.seekTo(s, true);
}
function setVolume(v) {
  P.volume = Math.max(0, Math.min(100, v)); $('vol').value = P.volume;
  if (P.ready) P.player.setVolume(P.volume);
  saveQueue();
}

// ---------- sleep timer ----------
function cancelSleep() { clearTimeout(P.sleepTimer); P.sleepEndsAt = null; P.sleepAfterSong = false; paintSleep(); }
function startSleep(min) {
  cancelSleep();
  P.sleepEndsAt = Date.now() + min * 60000;
  P.sleepTimer = setTimeout(fadeOutAndPause, min * 60000);
  paintSleep(); toast(T('Sleep timer: %lld min', min));
}
async function fadeOutAndPause() {
  const v = P.volume;
  for (let step = 1; step <= 10; step++) {
    if (!P.sleepEndsAt) { if (P.ready) P.player.setVolume(v); return; }     // cancelled meanwhile
    if (P.ready) P.player.setVolume(Math.round(v * (1 - step / 10)));
    await new Promise(r => setTimeout(r, 500));
  }
  if (P.ready) { P.player.pauseVideo(); P.player.setVolume(v); }
  P.sleepEndsAt = null; paintSleep();
}
function paintSleep() {
  let html;
  if (P.sleepEndsAt) { const left = Math.max(Math.round((P.sleepEndsAt - Date.now()) / 1000), 0); html = svg('moon') + `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`; }
  else if (P.sleepAfterSong) html = svg('moon') + T('End of song');
  else html = svg('moon') + T('Sleep');
  $('bSleep').innerHTML = html;
}

// ---------- painting the player ----------
const fmt = s => { const n = Math.max(Math.floor(s || 0), 0); return `${Math.floor(n / 60)}:${String(n % 60).padStart(2, '0')}`; };
let lastTitle = null;
function paintNow() {
  const t = current();
  const title = t ? t.title : T('Nothing playing');
  if (title !== lastTitle) { lastTitle = title; setMarquee(title); }
  $('channel').textContent = t ? t.channel : T('Search for a song below');
  $('bPlay').innerHTML = svg(P.isPlaying ? 'pause' : 'play');
  $('bShuffle').classList.toggle('on', P.shuffle); $('bRepeat').classList.toggle('on', P.repeatAll);
  $('viz').classList.toggle('on', P.isPlaying);
  $('title').classList.toggle('paused', !P.isPlaying);
  host.playState(P.isPlaying, t ? t.title : '');
}
function setMarquee(text) {
  const el = $('title'), sp = el.firstElementChild;
  sp.textContent = text; el.classList.remove('run');
  requestAnimationFrame(() => {
    const dist = sp.offsetWidth - el.clientWidth;
    if (dist > 1) { el.style.setProperty('--dist', dist + 'px'); el.style.setProperty('--dur', Math.max(dist / 30, 1) + 's'); el.classList.add('run'); }
  });
}
function paintTime() {
  if (!P.seeking) { $('seek').max = Math.max(P.duration, 1); $('seek').value = P.position; }
  $('tcur').textContent = fmt(P.position); $('tdur').textContent = fmt(P.duration);
  $('thinbar').style.width = (Math.min(Math.max(P.position / Math.max(P.duration, 1), 0), 1) * 100) + '%';
  if (S.tab === 3) paintLyricLine();
}
setInterval(() => {
  if (P.ready && P.player && P.player.getCurrentTime) {
    try {
      if (!P.seeking && P.loadedID) P.position = P.player.getCurrentTime() || 0;
      const d = P.player.getDuration(); if (d > 0) P.duration = d;
    } catch {}
    if (P.isPlaying) saveQueue();
  }
  paintTime();
}, 500);
setInterval(() => { if (P.sleepEndsAt) paintSleep(); }, 1000);

// ---------- small UI helpers ----------
let toastTimer;
function toast(text) { const t = $('toast'); t.textContent = text; t.hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { t.hidden = true; }, 2000); }
function showNote() {
  const h = $('hiddenNote'); h.hidden = !(S.hidden > 0 && S.tab === 0);
  h.textContent = S.hidden === 1 ? T('%lld unplayable video hidden', 1) : T('%lld unplayable videos hidden', S.hidden);
  const e = S.error || P.message; const en = $('errorNote'); en.hidden = !e; en.textContent = e || '';
}

function showMenu(x, y, items) {
  const m = $('menu');
  m.innerHTML = items.map((it, i) => it === '-' ? '<hr>' : it.head ? `<div class="head">${esc(it.head)}</div>`
    : `<button data-i="${i}" class="${it.danger ? 'danger' : ''}">${esc(it.label)}</button>`).join('');
  m.hidden = false;
  const r = m.getBoundingClientRect();
  m.style.left = Math.max(4, Math.min(x, innerWidth - r.width - 4)) + 'px';
  m.style.top = Math.max(4, Math.min(y, innerHeight - r.height - 4)) + 'px';
  m.onclick = e => { const b = e.target.closest('button'); if (!b) return; hideOverlays(); items[+b.dataset.i].fn(); };
}
function hideOverlays() { $('menu').hidden = true; $('popover').hidden = true; S.suggestOpen = false; $('suggest').hidden = true; }
document.addEventListener('mousedown', e => {
  if (!e.target.closest('#menu, #popover, #bColour, #suggest, #query')) hideOverlays();
});
document.addEventListener('keydown', e => { if (e.key === 'Escape') { hideOverlays(); closeModal(); } });

function modal(html, wire) {
  const m = $('modal'); m.innerHTML = `<div class="modalbg"><div class="dialog">${html}</div></div>`; m.hidden = false;
  m.querySelector('.modalbg').addEventListener('mousedown', e => { if (e.target.classList.contains('modalbg')) closeModal(); });
  wire(m.querySelector('.dialog'));
}
function closeModal() { $('modal').hidden = true; $('modal').innerHTML = ''; }
function promptName(title, initial, ok) {
  modal(`<h3>${esc(title)}</h3><input type="text" id="mName" placeholder="${esc(T('Name'))}" value="${esc(initial)}">
    <div class="btns"><button class="btn" id="mCancel">${T('Cancel')}</button><button class="btn primary" id="mOk">${T('OK')}</button></div>`, d => {
    const inp = d.querySelector('#mName'); inp.focus(); inp.select();
    const go = () => { const v = inp.value; closeModal(); ok(v); };
    d.querySelector('#mOk').onclick = go; d.querySelector('#mCancel').onclick = closeModal;
    inp.addEventListener('keydown', e => { if (e.key === 'Enter') go(); });
  });
}
function confirmBox(title, text, label, ok) {
  modal(`<h3>${esc(title)}</h3><p>${esc(text)}</p><div class="btns"><button class="btn" id="mCancel">${T('Cancel')}</button><button class="btn danger" id="mOk">${esc(label)}</button></div>`, d => {
    d.querySelector('#mOk').onclick = () => { closeModal(); ok(); }; d.querySelector('#mCancel').onclick = closeModal;
  });
}

// ---------- the list pane ----------
let view = { kind: 'none', tracks: [], reorder: false, ref: null };
function rowHTML(t, i, opts) {
  const fav = library.isFavorite(t);
  return `<div class="row ${opts.playing ? 'playing' : ''}" data-i="${i}" ${opts.reorder ? 'draggable="true"' : ''}>
    ${t.thumbnail ? `<img src="${esc(t.thumbnail)}" loading="lazy" alt="">` : '<div class="ph"></div>'}
    <div class="meta"><div class="t">${esc(t.title)}</div><div class="c">${esc(t.channel)}</div></div>
    ${opts.playing ? `<span class="eq">${svg('eq')}</span>` : ''}
    <button class="ib fav ${fav ? 'on' : ''}" data-act="fav" title="${esc(T('Favorite'))}">${svg(fav ? 'heartOn' : 'heart')}</button>
    <button class="ib" data-act="menu" title="${esc(T('Add to list…'))}">${svg('dots')}</button>
    ${opts.removable ? `<button class="ib" data-act="remove" title="${esc(T('Remove'))}">${svg('close')}</button>` : ''}
  </div>`;
}

function renderPane(keepScroll) {
  const pane = $('pane'); const top = keepScroll ? pane.scrollTop : 0;
  $('queueBar').hidden = S.tab !== 1;
  if (S.tab === 3) { renderLyrics(); return; }
  let html = '';
  if (S.tab === 0) {
    view = { kind: 'results', tracks: S.results };
    html = S.results.map((t, i) => rowHTML(t, i, {})).join('');
  } else if (S.tab === 1) {
    view = { kind: 'queue', tracks: P.queue, reorder: true };
    html = P.queue.map((t, i) => rowHTML(t, i, { playing: i === P.index, reorder: true, removable: i !== P.index })).join('')
      || `<div class="empty">${T('The queue is empty. Click a song to start.')}</div>`;
  } else if (S.tab === 2) { html = listsHTML(); }
  pane.innerHTML = html; pane.scrollTop = top;
}

function listsHTML() {
  const ref = S.openList;
  if (ref) {
    const tracks = library.tracks(ref);
    const reorder = !(ref === 'recent' || ref === 'forgotten');
    view = { kind: 'list', tracks, reorder, ref };
    const isPl = ref.startsWith('pl:');
    return `<div class="listhead">
        <button class="link" data-act="listsback">${svg('back', 'width="16" height="16"')}${T('Lists')}</button>
        <h4>${esc(library.name(ref))}</h4>
        <button class="btn small" data-act="listplay" ${tracks.length ? '' : 'disabled'}>${svg('play')} ${T('Play')}</button>
        <button class="btn small" data-act="listqueue" title="${esc(T('Add all to queue'))}" ${tracks.length ? '' : 'disabled'}>${svg('queueAdd')}</button>
        ${isPl ? `<button class="btn small danger" data-act="listdelete" title="${esc(T('Delete this list'))}">${svg('trash')}</button>` : ''}
      </div>` + (tracks.length ? tracks.map((t, i) => rowHTML(t, i, { reorder, removable: ref !== 'forgotten' })).join('')
      : `<div class="empty">${T('Empty. Right-click a song, or press its heart, to add it.')}</div>`);
  }
  view = { kind: 'lists', tracks: [] };
  const item = (act, icon, label, extra = '', style = '') =>
    `<button class="listrow" data-act="${act}" ${extra} style="${style}">${svg(icon, 'width="16" height="16"')}<span>${label}</span></button>`;
  return item('open', 'hourglass', T('Forgotten favorites  (%lld)', library.forgotten().length), 'data-ref="forgotten"')
    + item('open', 'clock', T('Recently played  (%lld)', library.recent.length), 'data-ref="recent"')
    + item('open', 'heartOn', T('Favorites  (%lld)', library.favorites.length), 'data-ref="favorites"', 'color:#e53935')
    + library.playlists.map(p => item('open', 'playlist', `${esc(p.name)}  (${p.tracks.length})`, `data-ref="pl:${p.id}" data-plid="${p.id}"`)).join('')
    + item('newlist', 'add', T('New list…'), '', 'color:var(--accent)');
}

// ---------- track menu ----------
function trackMenu(t, x, y) {
  const items = [];
  items.push({ label: T('Add to queue'), fn: () => { enqueue(t); toast(T('Added to queue')); } });
  items.push({ label: T('Play similar'), fn: async () => {
    spin(true);
    try {
      const [artist] = splitTitle(t);
      const r = await API.search(artist || t.title);
      const seen = new Set(P.queue.map(x => x.id));
      const more = r.tracks.filter(x => !seen.has(x.id));
      if (!more.length) { showNote(); S.error = T('No similar songs found.'); showNote(); return; }
      more.forEach(x => P.queue.push(withUid(x)));
      if (P.index == null) { P.index = P.queue.length - more.length; loadCurrent(); }
      queueChanged(); setTab(1); toast(T('%lld similar songs added', more.length));
    } catch (e) { S.error = e.message; showNote(); }
    finally { spin(false); }
  }});
  items.push({ label: library.isFavorite(t) ? T('Remove from favorites') : T('Add to favorites'), fn: () => favToggle(t) });
  if (S.tab === 2 && view.kind === 'list' && view.ref !== 'forgotten') {
    const i = view.tracks.findIndex(x => x.id === t.id);
    if (i >= 0) items.push({ label: T('Remove from this list'), danger: true, fn: () => { library.removeAt(view.ref, i); toast(T('Removed')); renderPane(true); } });
  }
  items.push('-', { head: T('Add to list') });
  for (const pl of library.playlists) items.push({ label: pl.name, fn: () => { toast(library.add(t, pl.id) ? T('Added to “%@”', pl.name) : T('Already in “%@”', pl.name)); renderPane(true); } });
  items.push({ label: T('New list…'), fn: () => promptName(T('New list'), '', n => { library.createList(n, [t]); toast(T('Added to new list')); renderPane(true); }) });
  showMenu(x, y, items);
}
function favToggle(t) {
  if (!library.toggleFavorite(t)) { toast(T('Already in Favorites')); return; }
  toast(library.isFavorite(t) ? T('Added to Favorites') : T('Removed from Favorites'));
  if (S.tab === 2 && S.openList === 'favorites' && !library.favorites.length) S.openList = null;   // nothing left to sort: back to the lists
  renderPane(true);
}

// ---------- pane events (delegated) ----------
const pane = $('pane');
pane.addEventListener('click', e => {
  const actEl = e.target.closest('[data-act]');
  const row = e.target.closest('.row');
  const act = actEl && actEl.dataset.act;
  const i = row ? +row.dataset.i : -1;
  const t = i >= 0 ? view.tracks[i] : null;
  switch (act) {
    case 'fav': return favToggle(t);
    case 'menu': { const r = actEl.getBoundingClientRect(); return trackMenu(t, r.left - 150, r.bottom + 2); }
    case 'remove':
      if (view.kind === 'queue') removeFromQueue(i); else { library.removeAt(view.ref, i); if (view.ref === 'favorites' && !library.favorites.length) S.openList = null; renderPane(true); }
      return;
    case 'open': S.openList = actEl.dataset.ref; return renderPane();
    case 'listsback': S.openList = null; return renderPane();
    case 'listplay': return (play(view.tracks, 0), setTab(1));
    case 'listqueue': view.tracks.forEach(enqueue); return toast(T('Added to queue'));
    case 'listdelete': return deleteListConfirm(S.openList.slice(3));
    case 'newlist': return promptName(T('New list'), '', n => { library.createList(n); toast(T('List created')); renderPane(true); });
  }
  if (row && t) {   // click on a row = play it
    if (view.kind === 'queue') playQueueAt(i); else play(view.tracks, i);
  }
});
pane.addEventListener('contextmenu', e => {
  e.preventDefault();
  const row = e.target.closest('.row'); const pl = e.target.closest('[data-plid]');
  if (pl) {
    const id = pl.dataset.plid; const p = library.playlists.find(x => x.id === id);
    return showMenu(e.clientX, e.clientY, [
      { label: T('Rename…'), fn: () => promptName(T('Rename list'), p.name, n => { library.rename(id, n); renderPane(true); }) },
      { label: T('Delete'), danger: true, fn: () => deleteListConfirm(id) }]);
  }
  if (row && view.tracks[+row.dataset.i]) trackMenu(view.tracks[+row.dataset.i], e.clientX, e.clientY);
});
function deleteListConfirm(id) {
  confirmBox(T('Delete this list?'), T('The songs themselves are not deleted from YouTube.'), T('Delete list'), () => {
    if (S.openList === 'pl:' + id) S.openList = null;
    library.deleteList(id); toast(T('List deleted')); renderPane(true);
  });
}
// drag to reorder (queue, favorites, your lists)
let dragFrom = null;
pane.addEventListener('dragstart', e => { const r = e.target.closest('.row'); if (r && view.reorder) { dragFrom = +r.dataset.i; e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', ''); } });
pane.addEventListener('dragover', e => { const r = e.target.closest('.row'); if (r && dragFrom != null) { e.preventDefault(); pane.querySelectorAll('.dragover').forEach(x => x.classList.remove('dragover')); r.classList.add('dragover'); } });
pane.addEventListener('drop', e => {
  const r = e.target.closest('.row'); e.preventDefault();
  if (r && dragFrom != null) {
    const to = +r.dataset.i;
    if (view.kind === 'queue') moveQueue(dragFrom, to); else { library.move(view.ref, dragFrom, to); renderPane(true); }
  }
  dragFrom = null;
});
pane.addEventListener('dragend', () => { dragFrom = null; pane.querySelectorAll('.dragover').forEach(x => x.classList.remove('dragover')); });

// ---------- lyrics tab ----------
function renderLyrics() {
  const pane = $('pane'); const t = current();
  if (!t) { pane.innerHTML = `<div class="empty">${T('Play a song to see its lyrics.')}</div>`; return; }
  if (S.lyricsFor !== t.id) { loadLyrics(t); }
  if (S.lyricsLoading) { pane.innerHTML = '<div class="empty"><span class="spin" style="display:inline-block"></span></div>'; return; }
  const l = S.lyrics;
  if (!l) { pane.innerHTML = `<div class="empty">${T('No lyrics found for this song.')}</div>`; return; }
  if (!l.synced.length) { pane.innerHTML = `<div class="plainl" style="padding:4px">${esc(l.plain)}</div>`; return; }
  pane.innerHTML = `<div id="lyrics"><div id="lyricbar"><span>${T('Lyrics: LRCLIB')}</span><span class="grow"></span>${T('Sync')}
      <button id="lyMinus">${svg('minus', 'width="16" height="16"')}</button><span id="lyOff">${S.lyricOffset.toFixed(1)}s</span>
      <button id="lyPlus">${svg('add', 'width="16" height="16"')}</button></div>
    <div id="lyricscroll">${l.synced.map(x => `<div class="ll" data-id="${x.id}" data-t="${x.time}">${esc(x.text)}</div>`).join('')}</div></div>`;
  $('lyMinus').onclick = () => { S.lyricOffset -= 0.5; $('lyOff').textContent = (S.lyricOffset >= 0 ? '+' : '') + S.lyricOffset.toFixed(1) + 's'; };
  $('lyPlus').onclick = () => { S.lyricOffset += 0.5; $('lyOff').textContent = (S.lyricOffset >= 0 ? '+' : '') + S.lyricOffset.toFixed(1) + 's'; };
  $('lyricscroll').onclick = e => { const el = e.target.closest('.ll'); if (el) seekTo(Math.max(+el.dataset.t - S.lyricOffset, 0)); };
  S.lyricIdx = -2; paintLyricLine();
}
async function loadLyrics(t) {
  S.lyricsFor = t.id; S.lyrics = null; S.lyricOffset = 0;
  if (lyricCache.has(t.id)) { S.lyrics = lyricCache.get(t.id); return; }
  if (lyricMissing.has(t.id)) return;
  S.lyricsLoading = true; renderLyrics();
  let r = null; try { r = await fetchLyrics(t); } catch {}
  S.lyricsLoading = false;
  if (S.lyricsFor !== t.id) return;               // song changed while loading
  if (r) { lyricCache.set(t.id, r); S.lyrics = r; } else lyricMissing.add(t.id);
  if (S.tab === 3) renderLyrics();
}
function paintLyricLine() {
  const l = S.lyrics; if (!l || !l.synced.length || !$('lyricscroll')) return;
  const now = P.position + S.lyricOffset;
  let idx = -1; for (let i = 0; i < l.synced.length; i++) { if (l.synced[i].time <= now) idx = i; else break; }
  if (idx === S.lyricIdx) return;
  S.lyricIdx = idx;
  const box = $('lyricscroll');
  box.querySelectorAll('.cur').forEach(x => x.classList.remove('cur'));
  const el = box.querySelector(`[data-id="${idx}"]`);
  if (el) { el.classList.add('cur'); box.scrollTo({ top: el.offsetTop - box.clientHeight / 2 + el.clientHeight / 2, behavior: 'smooth' }); }
}

// ---------- search ----------
function setTab(v) {
  S.tab = v;
  document.querySelectorAll('#tabs button').forEach(b => b.classList.toggle('on', +b.dataset.v === v));
  showNote(); renderPane();
}
$('tabs').onclick = e => { const b = e.target.closest('button'); if (b) setTab(+b.dataset.v); };
function spin(on) { S.searching = on; $('spin').hidden = !on; }

async function runSearch() {
  const q = $('query').value.trim(); if (!q) return;
  spin(true); S.error = null; S.hidden = 0; setTab(0); hideOverlays();
  const link = parseLink(q);
  if (!link) library.recordSearch(q);
  $('query').blur();
  try {
    if (link && link.playlist) await openPlaylist(link.playlist);
    else if (link && link.video) {
      const r = await API.video(link.video);
      S.results = r.tracks; S.hidden = r.hidden;
      if (!r.tracks.length) S.error = T("That video can't be played here.");
    } else { const r = await API.search(q); S.results = r.tracks; S.hidden = r.hidden; }
  } catch (e) { S.error = e.message; }
  spin(false); showNote(); renderPane();
}

/** A pasted YouTube playlist link: loads every playable track (up to 200) and plays it. */
async function openPlaylist(id) {
  spin(true);
  try {
    const r = await API.playlistTracks(id);
    if (!r.tracks.length) { S.error = T('No playable songs in that playlist.'); return; }
    play(r.tracks, 0); setTab(1);
    toast(r.hidden > 0 ? T('Playing %lld songs (%lld hidden)', r.tracks.length, r.hidden) : T('Playing %lld songs', r.tracks.length));
  } catch (e) { S.error = e.message; }
  finally { spin(false); showNote(); }
}

// search history dropdown
function showSuggest() {
  const q = $('query').value.trim().toLowerCase();
  const list = library.searches.filter(s => !q || (s.toLowerCase().includes(q) && s.toLowerCase() !== q)).slice(0, 6);
  const box = $('suggest');
  if (!list.length) { box.hidden = true; return; }
  box.innerHTML = list.map(s => `<button data-q="${esc(s)}">${svg('clock', 'width="14" height="14"')}<span>${esc(s)}</span></button>`).join('')
    + '<button class="clear" data-clear="1">' + T('Clear search history') + '</button>';
  box.hidden = false;
}
$('query').addEventListener('focus', showSuggest);
$('query').addEventListener('input', showSuggest);
$('query').addEventListener('keydown', e => { if (e.key === 'Enter') runSearch(); });
$('suggest').addEventListener('mousedown', e => {
  e.preventDefault();
  const b = e.target.closest('button'); if (!b) return;
  if (b.dataset.clear) { library.clearSearches(); $('suggest').hidden = true; return; }
  $('query').value = b.dataset.q; runSearch();
});

// ---------- transport wiring ----------
$('bPlay').onclick = togglePlay; $('bStop').onclick = stop; $('bNext').onclick = next; $('bPrev').onclick = previous;
$('bShuffle').onclick = () => { P.shuffle = !P.shuffle; saveQueue(); paintNow(); };
$('bRepeat').onclick = () => { P.repeatAll = !P.repeatAll; saveQueue(); paintNow(); };
$('vol').oninput = e => setVolume(+e.target.value);
$('seek').addEventListener('input', e => { P.seeking = true; P.position = +e.target.value; $('tcur').textContent = fmt(P.position); });
$('seek').addEventListener('change', e => { P.seeking = false; seekTo(+e.target.value); });
$('autoplay').onchange = e => { P.autoplay = e.target.checked; settings.autoplay = P.autoplay; saveSettings(); };
$('saveQueue').onclick = () => promptName(T('Save queue as list'), '', n => { library.createList(n, P.queue); toast(T('Queue saved as list')); });
$('bExpand').onclick = $('bExpandMini').onclick = () => setMode('full');
$('bShade').onclick = () => setMode('shade'); $('bMini').onclick = () => setMode('mini');
$('bPin').onclick = () => { S.pinned = !S.pinned; host.setPin(S.pinned); $('bPin').classList.toggle('on', S.pinned); };
$('bSleep').onclick = e => {
  const r = e.currentTarget.getBoundingClientRect();
  const items = [15, 30, 45, 60, 90].map(m => ({ label: T('%lld minutes', m), fn: () => startSleep(m) }));
  items.push({ label: T('After this song'), fn: () => { cancelSleep(); P.sleepAfterSong = true; paintSleep(); toast(T('Stops after this song')); } });
  if (P.sleepEndsAt || P.sleepAfterSong) items.push('-', { label: T('Cancel timer'), fn: () => { cancelSleep(); toast(T('Timer cancelled')); } });
  showMenu(r.left, r.top - 220, items);
};
$('bColour').onclick = () => {
  const pop = $('popover');
  if (!pop.hidden) { pop.hidden = true; return; }
  const sw = i => `<button data-i="${i}" title="${SHADES[i].name}" style="background:${hex(SHADES[i].hex)}">${settings.themeIndex === i ? '✓' : ''}</button>`;
  pop.innerHTML = `<h5>${T('Colour')}</h5><div class="sw">${[...Array(PINKS).keys()].map(sw).join('')}</div>
    <h5 style="margin-top:12px">Bosch</h5><div class="sw">${SHADES.map((_, i) => i).filter(i => i >= PINKS).map(sw).join('')}</div>
    <div class="muted small" style="margin-top:8px" id="themeName">${SHADES[settings.themeIndex].name}</div>
    <hr style="border:0;border-top:1px solid var(--line);margin:10px 0">
    <h5>${T('Mode')}</h5>
    <button data-mode="light" class="modebtn">☀ ${T('Light')} <span style="color:var(--accent)">${settings.dark ? '' : '✓'}</span></button>
    <button data-mode="dark" class="modebtn">🌙 ${T('Dark')} <span style="color:var(--accent)">${settings.dark ? '✓' : ''}</span></button>`;
  pop.hidden = false;
  pop.onclick = e => {
    const m = e.target.closest('button[data-mode]');
    if (m) { settings.dark = m.dataset.mode === 'dark'; saveSettings(); applyTheme(); $('bColour').click(); $('bColour').click(); return; }
    const b = e.target.closest('button[data-i]'); if (!b) return; settings.themeIndex = +b.dataset.i; saveSettings(); applyTheme(); $('bColour').click(); $('bColour').click(); };
};
$('keySave').onclick = saveKey; $('keyDraft').addEventListener('keydown', e => { if (e.key === 'Enter') saveKey(); });
async function saveKey() { const v = $('keyDraft').value.trim(); if (!v) return; await host.setKey(v); $('keyDraft').value = ''; refreshKey(); }
async function refreshKey() { S.hasKey = await host.hasKey(); $('keysetup').hidden = S.hasKey; }

function setMode(m) {
  S.mode = m;
  const app = $('app'); app.className = m;
  const [w, h] = m === 'shade' ? [56, 28] : [151, 76];       // 4 cm x 2 cm at 96 dpi; the rolled-up strip is smaller
  const r = document.documentElement.style; r.setProperty('--vw', w + 'px'); r.setProperty('--vh', h + 'px');
  const ywBase = parseInt($('ytwrap').style.width, 10) || 400;
  $('ytwrap').style.transform = `scale(${w / ywBase})`;
  requestAnimationFrame(() => host.setMode(m, Math.ceil(document.getElementById('app').getBoundingClientRect().height)));
}

// ---------- settings dialog, backup ----------
function langSelect(id) {
  return `<select id="${id}">${window.LANGS.map(([c, n]) => `<option value="${c}" ${c === curLang ? 'selected' : ''}>${esc(n)}</option>`).join('')}</select>`;
}
function openSettings() {
  modal(`<h3>${T('Settings')}</h3>
    <p>${S.hasKey ? T('YouTube Data API key: saved (encrypted on this PC).') : T('YouTube Data API key: not set.')}</p>
    <input type="password" id="mKey" placeholder="${esc(S.hasKey ? T('Paste a new key to replace it') : 'AIzaSy…')}" autocomplete="off">
    <div class="stack"><button class="btn primary" id="mSaveKey">${T('Save key')}</button><button class="btn danger" id="mClearKey" ${S.hasKey ? '' : 'disabled'}>${T('Remove key')}</button></div>
    <hr style="border:0;border-top:1px solid var(--line);width:100%">
    <p>${T('Language')}</p>
    ${langSelect('mLang')}
    <hr style="border:0;border-top:1px solid var(--line);width:100%">
    <p>${T('Backup: your favorites, lists and history (same file format on Mac and Windows).')}</p>
    <div class="stack"><button class="btn" id="mExport">${T('Export…')}</button><button class="btn" id="mImport">${T('Import…')}</button></div>
    <p class="small">${esc(T('Data folder: %@', host.info.dataDir))}</p>
    <div class="btns"><button class="btn" id="mClose">${T('Close')}</button></div>`, d => {
    d.querySelector('#mClose').onclick = closeModal;
    d.querySelector('#mLang').onchange = e => { setLang(e.target.value); openSettings(); };
    d.querySelector('#mSaveKey').onclick = async () => { const v = d.querySelector('#mKey').value.trim(); if (v) { await host.setKey(v); await refreshKey(); closeModal(); toast(T('Key saved')); } };
    d.querySelector('#mClearKey').onclick = async () => { await host.clearKey(); await refreshKey(); closeModal(); toast(T('Key removed')); };
    d.querySelector('#mExport').onclick = () => { closeModal(); doExport(); };
    d.querySelector('#mImport').onclick = () => { closeModal(); doImport(); };
  });
}
// First start: ask which language to use (English is the default).
function askLanguageFirstRun() {
  modal(`<h3 style="text-align:center">🌐 Choose your language</h3>
    ${window.LANGS.map(([c, n]) => `<button class="btn ${c === 'en' ? 'primary' : ''}" data-lang="${c}" style="justify-content:center">${esc(n)}</button>`).join('')}
    <p class="small" style="text-align:center">You can change this later with the globe button.</p>`, d => {
    d.addEventListener('click', e => { const b = e.target.closest('[data-lang]'); if (b) { closeModal(); setLang(b.dataset.lang); } });
  });
}
// ---------- language switching ----------
const labelsForMain = () => ({ file: T('File'), exportLib: T('Export Library…'), importLib: T('Import Library…'), settings: T('Settings…'), quit: T('Quit'),
  playback: T('Playback'), toggle: T('Play / Pause'), next: T('Next'), prev: T('Previous'), show: T('Show yPlayr'), play: T('Play'), pause: T('Pause') });
/** Static texts of index.html */
function applyLang() {
  document.documentElement.lang = curLang;
  const set = (id, key, attr) => { const el = $(id); if (!el) return; if (attr) el.setAttribute(attr, T(key)); else el.textContent = T(key); };
  set('query', 'Search YouTube music', 'placeholder');
  document.querySelector('#keysetup h3').textContent = T('Paste your YouTube API key');
  $('keySave').textContent = T('Save key');
  document.querySelector('#keysetup p').textContent = T('Stored encrypted on this PC (Windows data protection) and never leaves it, except to talk to YouTube.');
  const tb = document.querySelectorAll('#tabs button'); tb[0].textContent = T('Results'); tb[1].textContent = T('Queue (%lld)', P.queue.length); tb[2].textContent = T('Lists'); tb[3].textContent = T('Lyrics');
  $('autoplay').parentElement.lastChild.textContent = ' ' + T('Autoplay similar songs');
  $('autoplay').closest('label').title = T('When the queue ends, add more songs by the same artist');
  $('saveQueue').textContent = T('Save queue as list…');
  set('bShuffle', 'Shuffle', 'title'); set('bPrev', 'Previous', 'title'); set('bPlay', 'Play / Pause', 'title'); set('bNext', 'Next', 'title'); set('bStop', 'Stop', 'title');
  set('bRepeat', 'Repeat all', 'title'); set('vol', 'Volume', 'title'); set('bExpand', 'Expand', 'title'); set('bExpandMini', 'Expand', 'title');
  set('bColour', 'Colour', 'title'); set('bSleep', 'Sleep timer', 'title'); set('bSettings', 'Settings (Ctrl+,)', 'title');
  set('bShade', 'Roll up to a thin strip', 'title'); set('bMini', 'Mini mode', 'title'); set('bLang', 'Language', 'title'); set('bPin', 'Keep window on top', 'title');
  $('bPin').innerHTML = svg('pin') + esc(T('Pin'));
  host.setLabels(labelsForMain());
}
function setLang(code) {
  curLang = code; settings.lang = code; saveSettings();
  applyLang(); lastTitle = null; paintNow(); paintSleep(); showNote(); renderPane(true); hideOverlays();
}
$('bSettings').onclick = openSettings;
$('bLang').innerHTML = svg('globe');
$('bLang').onclick = e => { const r = e.currentTarget.getBoundingClientRect(); showMenu(r.left, r.top - 260, window.LANGS.map(([c, n]) => ({ label: (c === curLang ? '✓ ' : '') + n, fn: () => setLang(c) }))); };
function info(title, text) { modal(`<h3>${esc(title)}</h3><p>${esc(text)}</p><div class="btns"><button class="btn primary" id="mOk">${T('OK')}</button></div>`, d => { d.querySelector('#mOk').onclick = closeModal; }); }
async function doExport() {
  const d = new Date(); const stamp = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const name = await host.exportFile(`yPlayr-Library-${stamp}.json`, library.exportData());
  if (name) info(T('Backup saved'), T('%lld favorites and %lld lists saved to “%@”.', library.favorites.length, library.playlists.length, name));
}
async function doImport() {
  const text = await host.importFile(); if (text == null) return;
  try { const s = library.importData(text); info(T('Backup imported'), T('Added %lld lists, %lld favorites and %lld songs to existing lists.', s.lists, s.favs, s.songs)); renderPane(true); }
  catch (e) { info(T('Import failed'), T("That doesn't look like a yPlayr backup.\n%@", e.message)); }
}

// ---------- commands from the main process (menu, tray, global shortcuts, media keys) ----------
host.onCommand(c => {
  ({ toggle: togglePlay, next, prev: previous, volup: () => setVolume(P.volume + 10), voldown: () => setVolume(P.volume - 10),
    stop, settings: openSettings, export: doExport, import: doImport }[c] || (() => {}))();
});
document.addEventListener('keydown', e => {
  if (e.target.tagName === 'INPUT' && e.target.type !== 'range') return;
  if (e.code === 'Space') { e.preventDefault(); togglePlay(); }
});

// ---------- start ----------
(async function init() {
  // decorative visualizer bars
  $('viz').innerHTML = Array.from({ length: 24 }, (_, i) => `<i style="--d:${(0.35 + ((i * 37) % 17) / 20).toFixed(2)}s;--l:${(-(i * 0.13) % 1).toFixed(2)}s"></i>`).join('');
  $('icSearch').innerHTML = svg('search', 'width="16" height="16"');
  $('volIcon').innerHTML = svg('volume');
  $('bShuffle').innerHTML = svg('shuffle'); $('bRepeat').innerHTML = svg('repeat');
  $('bPrev').innerHTML = svg('prev'); $('bStop').innerHTML = svg('stop'); $('bNext').innerHTML = svg('next');
  $('bExpand').innerHTML = svg('expand'); $('bExpandMini').innerHTML = svg('expand');
   $('bColour').innerHTML = svg('palette');
  $('bShade').innerHTML = svg('rollup'); $('bMini').innerHTML = svg('compress');
  $('autoplay').checked = P.autoplay;
  restoreQueue();
  $('vol').value = P.volume; $('saveQueue').hidden = !P.queue.length;
  const scale = await host.getScale().catch(() => 1);
  if (scale > 1) $('ytwrap').style.width = Math.round(400 * Math.min(scale, 1.5)) + 'px';
  applyLang(); applyTheme(); if (!settings.lang) askLanguageFirstRun(); setMode('full'); paintSleep(); paintNow(); paintTime(); renderPane(); refreshKey();
  host.onUpdateAvailable(v => {
    const t = $('toast'); t.innerHTML = esc(T('Update v%@ available — click to download', v));
    t.hidden = false; clearTimeout(toastTimer);
    t.onclick = () => { t.hidden = true; host.downloadUpdate(); t.onclick = null; };
    toastTimer = setTimeout(() => { t.hidden = true; t.onclick = null; }, 8000);
  });
  host.onUpdateReady(() => {
    const t = $('toast'); t.innerHTML = esc(T('Update ready — click to restart and install'));
    t.hidden = false; clearTimeout(toastTimer);
    t.onclick = () => { host.installUpdate(); t.onclick = null; };
  });
})();
