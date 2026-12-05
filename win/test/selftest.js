// Self-test for the non-UI logic. Run with: npm test   (no network, no files touched)
const assert = require('node:assert');
const { Library, parseLink, splitTitle, parseLRC, makeYouTube, parseDuration, formatDuration, cleanTrack } = require('../renderer/core.js');

let failures = 0;
function check(ok, what) { console.log(ok ? '  ok   ' : '  FAIL ', what); if (!ok) failures++; }
const track = (id, title, ch = 'C') => ({ id, title: title || id, channel: ch, thumbnail: null });

console.log('Library: save / reload');
const a = new Library();
a.toggleFavorite(track('fav1')); a.toggleFavorite(track('fav2'));
const listID = a.createList('Workout', [track('s1'), track('s2')]);
a.recordSearch('queen'); a.recordSearch('Queen'); a.recordSearch('abba');
for (let i = 0; i < 3; i++) a.recordPlayed(track('loved'));
a.recordPlayed(track('once'));
check(a.favorites.length === 2 && a.isFavorite(track('fav1')), 'favorites stored');
check(JSON.stringify(a.searches) === JSON.stringify(['abba', 'Queen']), 'search history de-duplicated, newest first');
check(a.recent[0].id === 'once' && a.recent.length === 2, 'recently played newest first, no duplicates');
const re = new Library(JSON.parse(a.exportData()));
check(re.favorites.length === 2 && re.playlists[0].tracks.length === 2, 'data survives restart');
check(re.recent.length === 2 && re.searches.length === 2, 'history survives restart');

console.log('Duplicates');
const dd = new Library();
dd.toggleFavorite(track('v1', 'Song', 'Band'));
check(dd.toggleFavorite(track('v2', 'song', 'band')) === false && dd.favorites.length === 1, 'same song under another id is not favorited twice');
const dl = dd.createList('L');
check(dd.add(track('v3', 'Song', 'Band'), dl) === true && dd.playlists[0].tracks.length === 1, 'song added to list');
check(dd.add(track('v3', 'Song', 'Band'), dl) === false && dd.playlists[0].tracks.length === 1, 'song not added to a list twice');
const fl = new Library(); fl.toggleFavorite(track('z')); const l2 = fl.createList('X'); fl.add(track('z'), l2);
check(fl.favorites.length === 0, 'filing a favorite into a list removes it from Favorites');

console.log('Library: history cap');
const cap = new Library();
for (let i = 0; i < 130; i++) cap.recordPlayed(track('x' + i));
for (let i = 0; i < 40; i++) cap.recordSearch('q' + i);
check(cap.recent.length === 100 && cap.recent[0].id === 'x129', 'recently played capped at 100');
check(cap.searches.length === 30, 'search history capped at 30');

console.log('Backup: export / import');
const data = a.exportData();
const b = new Library();
b.toggleFavorite(track('fav2')); b.toggleFavorite(track('other'));
const sum = b.importData(data);
check(b.favorites.length === 3, 'favorites merged without duplicates (got ' + b.favorites.length + ')');
check(b.playlists.length === 1 && b.playlists[0].id === listID && b.playlists[0].name === 'Workout', 'list restored');
check(sum.lists === 1 && sum.favs === 1, "import counts: " + JSON.stringify(sum));
b.importData(data);
check(b.favorites.length === 3 && b.playlists.length === 1 && b.playlists[0].tracks.length === 2, 'importing twice changes nothing');
check(b.stats.get('loved').count === 3, 'play counts restored');
let failed = false; try { b.importData('not json'); } catch (e) { failed = true; }
check(failed, 'garbage file is rejected');
check(b.favorites.length === 3, 'library untouched after a failed import');
// a backup made by the macOS app (dates = seconds since 2001) is read correctly
const mac = { favorites: [], playlists: [], stats: [{ track: track('m'), count: 4, last: 700000000 }] };
const m = new Library(mac);
check(Math.abs(m.stats.get('m').last - Date.UTC(2023, 2, 8, 20, 26, 40)) < 1000 * 3600 * 24 * 2, 'macOS backup dates converted');
check(new Library(JSON.parse(m.exportData())).stats.get('m').last === m.stats.get('m').last, 'dates round-trip');

console.log('Forgotten favorites');
const g = new Library();
g.toggleFavorite(track('never-played'));
for (let i = 0; i < 4; i++) g.recordPlayed(track('often'));
g.recordPlayed(track('rare'));
const now = Date.now();
check(JSON.stringify(g.forgotten(now).map(t => t.id)) === JSON.stringify(['never-played']), 'only never-played favorite qualifies today');
const ids = g.forgotten(now + 20 * 86400000).map(t => t.id);
check(ids[0] === 'often', 'after 20 days the often-played song comes first');
check(!ids.includes('rare'), 'rarely played, not favorited song is not listed');

console.log('Lists: move / remove');
const mv = new Library(); mv.toggleFavorite(track('1')); mv.toggleFavorite(track('2')); mv.toggleFavorite(track('3'));   // 3,2,1
mv.move('favorites', 0, 2); check(mv.favorites.map(t => t.id).join() === '2,1,3', 'move to the end');
mv.removeAt('favorites', 1); check(mv.favorites.map(t => t.id).join() === '2,3', 'remove one');

console.log('Lyrics: title cleaning');
const sp = (t, c = 'Chan') => splitTitle(track('x', t, c));
check(sp('Queen – Bohemian Rhapsody (Official Video Remastered)').join('|') === 'Queen|Bohemian Rhapsody', 'dash + brackets');
check(sp('Daft Punk - Get Lucky (Official Audio) [HD]').join('|') === 'Daft Punk|Get Lucky', 'audio + HD tags');
check(sp('Imagine', 'John Lennon - Topic').join('|') === 'John Lennon|Imagine', 'channel as artist fallback');
check(sp('Song | Artist Live')[0] === 'Song', 'pipe separator');

console.log('Lyrics: synced parsing');
const lines = parseLRC('[ar:Queen]\n[00:12.50] Is this the real life?\n[00:07.13]First\n[01:02.00]\n[00:30.00][01:30.00]Chorus');
check(lines.length === 5, '5 timed lines, metadata tag ignored (got ' + lines.length + ')');
check(lines.every((l, i) => i === 0 || lines[i - 1].time <= l.time), 'sorted by time');
check(lines[0].text === 'First' && Math.abs(lines[0].time - 7.13) < 0.001, 'first line and time');
check(lines.some(l => l.text === '♪'), 'empty line shown as ♪');
check(lines.filter(l => l.text === 'Chorus').length === 2, 'repeated timestamps expand');

console.log('Links');
check(parseLink('https://www.youtube.com/playlist?list=PL123abc').playlist === 'PL123abc', 'playlist link');
check(parseLink('https://www.youtube.com/watch?v=fJ9rUzIMcZQ').video === 'fJ9rUzIMcZQ', 'video link');
check(parseLink('https://youtu.be/fJ9rUzIMcZQ').video === 'fJ9rUzIMcZQ', 'short link');
check(parseLink('https://www.youtube.com/watch?v=abc&list=PL999').playlist === 'PL999', 'video inside playlist -> playlist');
check(parseLink('queen bohemian rhapsody') === null, 'plain text is not a link');

console.log('YouTube API: playability filter (fake server)');
(async () => {
  const calls = [];
  const fake = async (path, p) => {
    calls.push(path);
    if (path === 'search') return { items: ['ok', 'noembed', 'priv', 'age', 'geo', 'blk'].map(videoId => ({ id: { videoId } })) };
    const v = (id, extra = {}) => ({ id, snippet: { title: 'T &amp; ' + id, channelTitle: 'Ch', thumbnails: { medium: { url: 'http://t/' + id } } },
      status: { embeddable: true, privacyStatus: 'public' }, contentDetails: {}, ...extra });
    return { items: [
      v('ok'), v('noembed', { status: { embeddable: false } }), v('priv', { status: { embeddable: true, privacyStatus: 'private' } }),
      v('age', { contentDetails: { contentRating: { ytRating: 'ytAgeRestricted' } } }),
      v('geo', { contentDetails: { regionRestriction: { blocked: ['DE'] } } }),
      v('blk') ] };
  };
  const yt = makeYouTube(fake, { region: () => 'DE', blocked: () => ['blk'] });
  const r = await yt.search('x');
  check(r.tracks.map(t => t.id).join() === 'ok' && r.hidden === 5, 'only the playable video survives (hidden=' + r.hidden + ')');
  check(r.tracks[0].title === 'T & ok', 'HTML entities decoded');
  check(!!r.tracks[0].thumbnail, 'thumbnail kept');

  console.log('Backups are untrusted input');
  const evil = new Library({ favorites: [
      { id: "x');alert(1);('", title: 'bad id', channel: 'c' },
      { id: 'good_ID-1', title: 'T', channel: 'C', thumbnail: 'http://evil.example/p.png' },
      { id: 'good2', title: 'T2', channel: 'C', thumbnail: 'https://i.ytimg.com/vi/x/default.jpg' },
      null, 'junk' ],
    playlists: [{ id: '<img src=x>', name: 'L', tracks: [{ id: '../../etc', title: 't', channel: 'c' }] }, 'junk'],
    stats: [{ track: { id: 'a b', title: 't', channel: 'c' }, count: 1, last: 0 }, null], searches: ['ok', 5, {}] });
  check(evil.favorites.map(t => t.id).join() === 'good_ID-1,good2', 'invalid song ids are dropped on import');
  check(evil.favorites[0].thumbnail === null, 'non-YouTube thumbnail removed');
  check(evil.favorites[1].thumbnail.startsWith('https://i.ytimg.com/'), 'YouTube thumbnail kept');
  check(/^[A-Za-z0-9_-]+$/.test(evil.playlists[0].id) && evil.playlists[0].tracks.length === 0, 'odd list id replaced, bad track dropped');
  check(evil.stats.size === 0 && evil.searches.join() === 'ok', 'bad stats and searches dropped');

  console.log('Song lengths, artists (new in 1.2)');
  check(parseDuration('PT1H2M30S') === 3750 && parseDuration('PT3M45S') === 225 && parseDuration('PT45S') === 45, 'ISO durations parsed');
  check(parseDuration('P1D') === null && parseDuration(undefined) === null && parseDuration('PT') === null, 'odd durations rejected');
  check(formatDuration(215) === '3:35' && formatDuration(3725) === '1:02:05' && formatDuration(undefined) === '', 'durations formatted');
  const ct = cleanTrack({ id: 'abc', title: 'x', duration: 200.7, channelID: 'UCabc_1' });
  check(ct.duration === 200 && ct.channelID === 'UCabc_1', 'length and channel kept on a song');
  const bad = cleanTrack({ id: 'abc', title: 'x', duration: -5, channelID: '<script>' });
  check(bad.duration === undefined && bad.channelID === undefined, 'bad length / channel id dropped');
  const macSong = new Library({ favorites: [{ id: 'm1', title: 'T', channel: 'C', duration: 187, channelID: 'UCmac' }], playlists: [] });
  check(macSong.favorites[0].duration === 187 && JSON.parse(macSong.exportData()).favorites[0].channelID === 'UCmac', 'Mac backup lengths/channels round-trip');
  const yt2 = makeYouTube(async (path, p) => {
    if (path === 'search') return { items: [{ id: { videoId: 'a1' } }] };
    if (path === 'channels') return { items: [{ snippet: { title: 'Band &amp; Co', thumbnails: { medium: { url: 'https://yt3.ggpht.com/x' } } }, statistics: { subscriberCount: '12345' } }] };
    if (p.part === 'contentDetails') return { items: [{ id: 'a1', contentDetails: { duration: 'PT2M10S' } }] };
    if (p.part === 'snippet') return { items: [{ snippet: { channelId: 'UCband' } }] };
    return { items: [{ id: 'a1', snippet: { title: 'S', channelTitle: 'Band', channelId: 'UCband', thumbnails: {} }, status: { embeddable: true }, contentDetails: { duration: 'PT3M5S' } }] };
  }, { region: () => 'US', blocked: () => [] });
  const sr = await yt2.search('x');
  check(sr.tracks[0].duration === 185 && sr.tracks[0].channelID === 'UCband', 'search results carry length and channel id');
  check((await yt2.durations(['a1'])).a1 === 130, 'durations lookup');
  check((await yt2.channelID('a1')) === 'UCband', 'channel of a video');
  const ai = await yt2.artistInfo('UCband');
  check(ai.name === 'Band & Co' && ai.subscribers === 12345 && ai.image.startsWith('https://yt3.ggpht.com/'), 'artist info');
  check((await yt2.channelTop('UCband')).tracks.length === 1, 'channel top songs');

  console.log('Reorder lists');
  const rl = new Library(); const l1 = rl.createList('A'), l2 = rl.createList('B'), l3 = rl.createList('C');
  rl.movePlaylist(2, 0);
  check(rl.playlists.map(p => p.name).join('') === 'CAB', 'list moved to the front');
  rl.movePlaylist(0, 5); rl.movePlaylist(-1, 0);
  check(rl.playlists.map(p => p.name).join('') === 'CAB', 'out-of-range moves are ignored');

  console.log(failures === 0 ? '\nALL TESTS PASSED' : '\n' + failures + ' TEST(S) FAILED');
  process.exit(failures === 0 ? 0 : 1);
})().catch(e => { console.error(e); process.exit(1); });
