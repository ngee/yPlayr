// Pure logic shared by the app and the self-test (no DOM, no Electron).
// A direct port of the macOS app's LibraryStore, YouTubeAPI, LyricsAPI.
(function (root) {
  'use strict';

  const REF_EPOCH_MS = 978307200 * 1000;   // the macOS app stores dates as seconds since 2001-01-01

  // ---------- helpers ----------
  const uuid = () => (root.crypto && root.crypto.randomUUID ? root.crypto.randomUUID()
    : 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => { const r = Math.random() * 16 | 0; return (c === 'x' ? r : (r & 3 | 8)).toString(16); }));

  // Backups are untrusted input: ids must look like YouTube ids, thumbnails must come from YouTube's image servers.
  const isVideoId = id => typeof id === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(id);
  const safeThumb = u => (typeof u === 'string' && /^https:\/\/[a-z0-9-]+\.ytimg\.com\//i.test(u)) ? u : null;
  const isChannelId = id => typeof id === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(id);
  const text = (s, max) => String(s == null ? '' : s).slice(0, max || 300);
  function cleanTrack(t) {
    t = t || {};
    const out = { id: t.id, title: text(t.title), channel: text(t.channel), thumbnail: safeThumb(t.thumbnail) };
    // Optional extras, same keys as the macOS app's backup: song length in seconds and the YouTube channel id.
    if (Number.isFinite(t.duration) && t.duration >= 0 && t.duration < 86400) out.duration = Math.floor(t.duration);
    if (isChannelId(t.channelID)) out.channelID = t.channelID;
    return out;
  }
  const goodTracks = list => (Array.isArray(list) ? list : []).filter(t => t && isVideoId(t.id)).map(cleanTrack);
  const songKey = t => (t.title + '|' + t.channel).toLowerCase().trim();
  const sameSong = (a, b) => a.id === b.id || songKey(a) === songKey(b);

  // ---------- Library ----------
  class Library {
    constructor(disk, onChange) {
      this.onChange = onChange || (() => {});
      this.favorites = []; this.playlists = []; this.recent = []; this.searches = [];
      this.stats = new Map();                 // id -> {track, count, last(ms)}
      if (disk) this._load(disk);
    }
    _load(d) {
      this.favorites = goodTracks(d.favorites);
      this.playlists = (Array.isArray(d.playlists) ? d.playlists : []).filter(p => p && typeof p === 'object').map(p => ({
        id: (typeof p.id === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(p.id)) ? p.id : uuid(), name: text(p.name, 200) || 'List', tracks: goodTracks(p.tracks) }));
      this.recent = goodTracks(d.recent);
      this.searches = (Array.isArray(d.searches) ? d.searches : []).filter(s => typeof s === 'string').map(s => text(s, 200));
      this.stats = new Map();
      for (const s of Array.isArray(d.stats) ? d.stats : []) {
        if (!s || !s.track || !isVideoId(s.track.id) || this.stats.has(s.track.id)) continue;
        const count = Number.isFinite(s.count) ? s.count : 0, last = Number.isFinite(s.last) ? s.last : 0;
        this.stats.set(s.track.id, { track: cleanTrack(s.track), count, last: last * 1000 + REF_EPOCH_MS });
      }
    }
    toDisk() {
      return {
        version: 2, favorites: this.favorites, playlists: this.playlists, recent: this.recent, searches: this.searches,
        stats: [...this.stats.values()].map(s => ({ track: s.track, count: s.count, last: (s.last - REF_EPOCH_MS) / 1000 })),
      };
    }
    changed() { this.onChange(); }

    // backup / restore: same file format as the macOS app, so backups work both ways
    exportData() { return JSON.stringify(this.toDisk(), null, 2); }
    importData(text) {
      let d;
      try { d = JSON.parse(text); } catch (e) { throw new Error('Not a JSON file.'); }
      if (!d || !Array.isArray(d.favorites) || !Array.isArray(d.playlists)) throw new Error('Missing favorites/playlists.');
      const incoming = new Library(d);
      let newFavs = 0, newLists = 0, newSongs = 0;
      for (const t of incoming.favorites) if (!this.favorites.some(f => f.id === t.id)) { this.favorites.push(t); newFavs++; }
      for (const p of incoming.playlists) {
        const mine = this.playlists.find(x => x.id === p.id);
        if (mine) {
          const have = new Set(mine.tracks.map(t => t.id));
          const add = p.tracks.filter(t => !have.has(t.id));
          mine.tracks.push(...add); newSongs += add.length;
        } else { this.playlists.push(p); newLists++; }
      }
      for (const t of incoming.recent) if (!this.recent.some(r => r.id === t.id)) this.recent.push(t);
      for (const s of incoming.searches) if (!this.searches.includes(s)) this.searches.push(s);
      for (const [id, st] of incoming.stats) {
        const mine = this.stats.get(id);
        if (mine) { mine.count = Math.max(mine.count, st.count); mine.last = Math.max(mine.last, st.last); }
        else this.stats.set(id, st);
      }
      this.recent = this.recent.slice(0, 100); this.searches = this.searches.slice(0, 30);
      this.changed();
      return { lists: newLists, favs: newFavs, songs: newSongs };
    }

    // history
    recordSearch(q) {
      const t = q.trim(); if (!t) return;
      this.searches = this.searches.filter(s => s.toLowerCase() !== t.toLowerCase());
      this.searches.unshift(t);
      if (this.searches.length > 30) this.searches.length = 30;
      this.changed();
    }
    clearSearches() { this.searches = []; this.changed(); }
    recordPlayed(t, now = Date.now()) {
      t = cleanTrack(t);
      this.recent = this.recent.filter(r => r.id !== t.id);
      this.recent.unshift(t);
      if (this.recent.length > 100) this.recent.length = 100;
      const st = this.stats.get(t.id) || { track: t, count: 0, last: now };
      st.count++; st.last = now; st.track = t;
      this.stats.set(t.id, st);
      if (this.stats.size > 500) {   // keep the file small: drop the oldest rarely-played songs
        const drop = [...this.stats.values()].filter(s => s.count < 3).sort((a, b) => a.last - b.last).slice(0, this.stats.size - 500);
        for (const d of drop) this.stats.delete(d.track.id);
      }
      this.changed();
    }
    /** Songs you loved but haven't played lately: played 3+ times (or favorited) and not heard for `days`. */
    forgotten(now = Date.now(), days = 14) {
      const cutoff = now - days * 86400000;
      const out = []; const seen = new Set();
      for (const s of this.stats.values()) if (s.count >= 3 && s.last < cutoff) { out.push([s.track, s.count]); seen.add(s.track.id); }
      for (const f of this.favorites) if (!seen.has(f.id)) {
        const s = this.stats.get(f.id);
        if (s) { if (s.last < cutoff) out.push([f, s.count]); } else out.push([f, 0]);
      }
      return out.sort((a, b) => b[1] - a[1]).slice(0, 50).map(x => x[0]);
    }

    // favorites
    isFavorite(t) { return this.favorites.some(f => f.id === t.id); }
    /** Toggles the favorite. Returns false (and changes nothing) if it duplicates a saved song. */
    toggleFavorite(t) {
      const i = this.favorites.findIndex(f => f.id === t.id);
      if (i >= 0) { this.favorites.splice(i, 1); this.changed(); return true; }
      if (this.favorites.some(f => sameSong(f, t))) return false;
      this.favorites.unshift(cleanTrack(t)); this.changed(); return true;
    }

    // lists
    createList(name, tracks = []) {
      const n = (name || '').trim();
      const p = { id: uuid(), name: n || 'New list', tracks: tracks.map(cleanTrack) };
      this.playlists.push(p);
      this._unfavorite(tracks); this.changed();
      return p.id;
    }
    rename(id, name) {
      const p = this.playlists.find(x => x.id === id);
      if (p && name.trim()) { p.name = name.trim(); this.changed(); }
    }
    /** Moves a list to a new position (drag your lists in the sidebar). `to` = final index. */
    movePlaylist(from, to) {
      if (from === to || from < 0 || to < 0 || from >= this.playlists.length || to >= this.playlists.length) return;
      const [p] = this.playlists.splice(from, 1); this.playlists.splice(to, 0, p); this.changed();
    }
    deleteList(id) { this.playlists = this.playlists.filter(p => p.id !== id); this.changed(); }
    /** Adds a song to a list. Returns false if the list already has it (it still leaves Favorites). */
    add(t, id) {
      const p = this.playlists.find(x => x.id === id);
      if (!p) return false;
      this._unfavorite([t]);
      let ok = false;
      if (!p.tracks.some(x => sameSong(x, t))) { p.tracks.push(cleanTrack(t)); ok = true; }
      this.changed(); return ok;
    }
    /** Favorites is the "unsorted" pile: once a song is filed into a list it leaves Favorites. */
    _unfavorite(tracks) {
      const ids = new Set(tracks.map(t => t.id));
      if (this.favorites.some(f => ids.has(f.id))) this.favorites = this.favorites.filter(f => !ids.has(f.id));
    }

    // list references: 'favorites' | 'recent' | 'forgotten' | 'pl:<id>'
    name(ref) {
      if (ref === 'favorites') return 'Favorites';
      if (ref === 'recent') return 'Recently played';
      if (ref === 'forgotten') return 'Forgotten favorites';
      const p = this.playlists.find(x => 'pl:' + x.id === ref);
      return p ? p.name : 'List';
    }
    tracks(ref) {
      if (ref === 'favorites') return this.favorites;
      if (ref === 'recent') return this.recent;
      if (ref === 'forgotten') return this.forgotten();
      const p = this.playlists.find(x => 'pl:' + x.id === ref);
      return p ? p.tracks : [];
    }
    _arr(ref) { return (ref === 'favorites' || ref === 'recent' || ref.startsWith('pl:')) ? this.tracks(ref) : null; }
    removeAt(ref, i) {
      const a = this._arr(ref); if (!a || ref === 'forgotten') return;
      a.splice(i, 1); this.changed();
    }
    move(ref, from, to) {            // `to` = final index
      if (ref === 'recent' || ref === 'forgotten') return;     // ordered automatically
      const a = this._arr(ref); if (!a || from === to) return;
      const [x] = a.splice(from, 1); a.splice(to, 0, x); this.changed();
    }
  }

  /** ISO 8601 duration ("PT1H2M30S", "PT3M45S", "PT45S") to seconds; null if it is not one. */
  function parseDuration(s) {
    const m = /^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/.exec(s || '');
    if (!m || (!m[1] && !m[2] && !m[3])) return null;
    return (+m[1] || 0) * 3600 + (+m[2] || 0) * 60 + (+m[3] || 0);
  }
  /** 215 -> "3:35", 3725 -> "1:02:05", unknown -> "" */
  function formatDuration(s) {
    if (!Number.isFinite(s) || s < 0) return '';
    const n = Math.floor(s), h = Math.floor(n / 3600), m = Math.floor((n % 3600) / 60), sec = n % 60;
    return h ? `${h}:${String(m).padStart(2, '0')}:${String(sec).padStart(2, '0')}` : `${m}:${String(sec).padStart(2, '0')}`;
  }

  // ---------- Links, titles, lyrics ----------
  function parseLink(text) {
    let url;
    try { url = new URL(text.trim()); } catch (e) { return null; }
    const host = url.hostname;
    if (!(host.includes('youtube.com') || host.includes('youtu.be'))) return null;
    const list = url.searchParams.get('list'), v = url.searchParams.get('v');
    if (list) return { playlist: list };
    if (v) return { video: v };
    const last = url.pathname.split('/').filter(Boolean).pop() || '';
    if (host.includes('youtu.be') && last.length > 5) return { video: last };
    return null;
  }

  /** "Queen – Bohemian Rhapsody (Official Video)" -> ["Queen", "Bohemian Rhapsody"] */
  function splitTitle(t) {
    let s = t.title;
    s = s.replace(/\(.*?\)|\[.*?\]|\{.*?\}/g, '');
    s = s.replace(/\b(official( music)? video|official audio|lyric video|lyrics|remastered( \d{4})?|hd|hq|4k)\b/gi, '');
    s = s.replace(/\s+/g, ' ').replace(/^[ \-–—|]+|[ \-–—|]+$/g, '');
    for (const sep of [' - ', ' – ', ' — ', ' | ']) {
      const i = s.indexOf(sep);
      if (i >= 0) {
        const a = s.slice(0, i).trim(), b = s.slice(i + sep.length).trim();
        if (a && b) return [a, b];
      }
    }
    let ch = t.channel;
    for (const junk of [' - Topic', 'VEVO', ' Official', 'Official ']) ch = ch.split(junk).join('');
    ch = ch.trim();
    return [ch || null, s];
  }

  function parseLRC(text) {
    const raw = [];
    for (const line of text.split('\n')) {
      let rest = line; const times = [];
      for (;;) {
        const m = /^\[(\d+):(\d+(?:\.\d+)?)\]/.exec(rest);
        if (!m) break;
        times.push(parseInt(m[1], 10) * 60 + parseFloat(m[2]));
        rest = rest.slice(m[0].length);
      }
      const words = rest.trim();
      for (const tm of times) raw.push([tm, words || '♪']);
    }
    raw.sort((a, b) => a[0] - b[0]);
    return raw.map((r, id) => ({ id, time: r[0], text: r[1] }));
  }

  // ---------- YouTube Data API ----------
  const decodeHTML = s => s
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n))
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
  // channel pictures come from Google's image hosts only
  const safeImage = u => (typeof u === 'string' && /^https:\/\/[a-z0-9-]+\.(ytimg|ggpht|googleusercontent)\.com\//i.test(u)) ? u : null;
  const thumb = th => (th && ((th.medium || th.default || {}).url)) || null;

  /** `call(path, params)` returns parsed JSON (the main process adds the API key) or throws. */
  function makeYouTube(call, opts) {
    const region = () => opts.region();
    const blocked = () => new Set(opts.blocked());

    async function playable(ids) {
      const bl = blocked();
      const wanted = ids.filter(id => !bl.has(id));
      const byID = new Map();
      for (let i = 0; i < wanted.length; i += 50) {
        const r = await call('videos', { part: 'snippet,status,contentDetails', id: wanted.slice(i, i + 50).join(',') });
        for (const v of r.items || []) {
          if (v.status && v.status.embeddable === false) continue;
          if (v.status && v.status.privacyStatus === 'private') continue;
          const cd = v.contentDetails || {};
          if (cd.contentRating && cd.contentRating.ytRating === 'ytAgeRestricted') continue;
          const rr = cd.regionRestriction;
          if (rr) {
            if (rr.blocked && rr.blocked.includes(region())) continue;
            if (rr.allowed && !rr.allowed.includes(region())) continue;
          }
          const track = { id: v.id, title: decodeHTML(v.snippet.title), channel: decodeHTML(v.snippet.channelTitle), thumbnail: thumb(v.snippet.thumbnails) };
          const d = parseDuration(cd.duration); if (d != null) track.duration = d;
          if (isChannelId(v.snippet.channelId)) track.channelID = v.snippet.channelId;
          byID.set(v.id, track);
        }
      }
      return wanted.map(id => byID.get(id)).filter(Boolean);
    }

    return {
      /** Songs. `hidden` = how many results were dropped because they can't be played here. */
      async search(q) {
        const r = await call('search', { part: 'id', q, type: 'video', videoCategoryId: '10', videoEmbeddable: 'true', maxResults: '30' });
        const ids = (r.items || []).map(i => i.id && i.id.videoId).filter(Boolean);
        const tracks = await playable(ids);
        return { tracks, hidden: ids.length - tracks.length };
      },
      /** All playable tracks of a playlist (up to 200). */
      async playlistTracks(playlistID) {
        const ids = []; let token = null;
        for (let n = 0; n < 4; n++) {
          const p = { part: 'snippet', playlistId: playlistID, maxResults: '50' };
          if (token) p.pageToken = token;
          const r = await call('playlistItems', p);
          for (const i of r.items || []) { const v = i.snippet && i.snippet.resourceId && i.snippet.resourceId.videoId; if (v) ids.push(v); }
          token = r.nextPageToken;
          if (!token) break;
        }
        const tracks = await playable(ids);
        return { tracks, hidden: ids.length - tracks.length };
      },
      async video(id) {
        const tracks = await playable([id]);
        return { tracks, hidden: 1 - tracks.length };
      },
      /** Lengths (seconds) of songs we only know by id (older saved songs). 1 quota unit per 50 videos. */
      async durations(ids) {
        const out = {};
        for (let i = 0; i < ids.length; i += 50) {
          const r = await call('videos', { part: 'contentDetails', id: ids.slice(i, i + 50).join(',') });
          for (const v of r.items || []) { const d = parseDuration(v.contentDetails && v.contentDetails.duration); if (d != null) out[v.id] = d; }
        }
        return out;
      },
      /** Channel of a video we only know by id. 1 quota unit. */
      async channelID(videoId) {
        const r = await call('videos', { part: 'snippet', id: videoId });
        const c = r.items && r.items[0] && r.items[0].snippet && r.items[0].snippet.channelId;
        return isChannelId(c) ? c : null;
      },
      /** Name, picture and follower count of a channel. 1 quota unit. */
      async artistInfo(channelId) {
        const r = await call('channels', { part: 'snippet,statistics', id: channelId });
        const i = r.items && r.items[0]; if (!i) return null;
        const st = i.statistics || {};
        const subs = st.hiddenSubscriberCount ? null : (st.subscriberCount != null && Number.isFinite(+st.subscriberCount) ? +st.subscriberCount : null);
        return { name: decodeHTML(i.snippet.title), image: safeImage(thumb(i.snippet.thumbnails)), subscribers: subs };
      },
      /** The most viewed playable videos of a channel (one search: 100 quota units, like a normal search). */
      async channelTop(channelId) {
        const r = await call('search', { part: 'id', channelId, type: 'video', order: 'viewCount', videoEmbeddable: 'true', maxResults: '30' });
        const ids = (r.items || []).map(i => i.id && i.id.videoId).filter(Boolean);
        const tracks = await playable(ids);
        return { tracks, hidden: ids.length - tracks.length };
      },
    };
  }

  const api = { isVideoId, safeThumb, Library, parseLink, splitTitle, parseLRC, sameSong, makeYouTube, decodeHTML, uuid, cleanTrack, parseDuration, formatDuration };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.Core = api;
})(typeof window !== 'undefined' ? window : globalThis);
