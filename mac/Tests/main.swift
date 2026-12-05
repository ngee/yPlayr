import Foundation

// Minimal self-test for the non-UI logic. Run with: ./scripts/selftest.sh
// Uses temporary files only; your real library is never touched.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok   " : "  FAIL ", what)
    if !ok { failures += 1 }
}

func track(_ id: String, _ title: String? = nil, _ ch: String = "C") -> Track {
    Track(id: id, title: title ?? id, channel: ch, thumbnail: nil)
}

@MainActor func run() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ymusic-selftest-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }

    print("Library: save / reload")
    let f1 = tmp.appendingPathComponent("a.json")
    let a = LibraryStore(fileURL: f1)
    a.toggleFavorite(track("fav1")); a.toggleFavorite(track("fav2"))
    let listID = a.createList("Workout", with: [track("s1"), track("s2")])
    a.recordSearch("queen"); a.recordSearch("Queen"); a.recordSearch("abba")
    for _ in 0..<3 { a.recordPlayed(track("loved")) }
    a.recordPlayed(track("once"))
    check(a.favorites.count == 2 && a.isFavorite(track("fav1")), "favorites stored")
    check(a.searches == ["abba", "Queen"], "search history de-duplicated, newest first")
    check(a.recent.first?.id == "once" && a.recent.count == 2, "recently played newest first, no duplicates")
    let reloaded = LibraryStore(fileURL: f1)
    check(reloaded.favorites.count == 2 && reloaded.playlists.first?.tracks.count == 2, "data survives restart")
    check(reloaded.recent.count == 2 && reloaded.searches.count == 2, "history survives restart")

    print("Duplicates")
    let dd = LibraryStore(fileURL: tmp.appendingPathComponent("dup.json"))
    dd.toggleFavorite(track("v1", "Song", "Band"))
    check(dd.toggleFavorite(track("v2", "song", "band")) == false && dd.favorites.count == 1, "same song under another id is not favorited twice")
    let dl = dd.createList("L")
    check(dd.add(track("v3", "Song", "Band"), to: dl) == true && dd.playlists[0].tracks.count == 1, "song added to list")
    check(dd.add(track("v3", "Song", "Band"), to: dl) == false && dd.playlists[0].tracks.count == 1, "song not added to a list twice")

    print("Library: history cap")
    let cap = LibraryStore(fileURL: tmp.appendingPathComponent("cap.json"))
    for i in 0..<130 { cap.recordPlayed(track("x\(i)")) }
    for i in 0..<40 { cap.recordSearch("q\(i)") }
    check(cap.recent.count == 100 && cap.recent.first?.id == "x129", "recently played capped at 100")
    check(cap.searches.count == 30, "search history capped at 30")

    print("Backup: export / import")
    let data = try a.exportData()
    let b = LibraryStore(fileURL: tmp.appendingPathComponent("b.json"))
    b.toggleFavorite(track("fav2")); b.toggleFavorite(track("other"))      // fav2 overlaps
    let summary = try b.importData(data)
    check(b.favorites.count == 3, "favorites merged without duplicates (got \(b.favorites.count))")
    check(b.playlists.count == 1 && b.playlists[0].id == listID && b.playlists[0].name == "Workout", "list restored")
    check(summary.contains("1 lists, 1 favorites"), "summary text: \(summary)")
    _ = try b.importData(data)
    check(b.favorites.count == 3 && b.playlists.count == 1 && b.playlists[0].tracks.count == 2, "importing twice changes nothing")
    check(b.stats["loved"]?.count == 3, "play counts restored")
    var failed = false
    do { _ = try b.importData(Data("not json".utf8)) } catch { failed = true }
    check(failed, "garbage file is rejected")
    check(b.favorites.count == 3, "library untouched after a failed import")

    print("Forgotten favorites")
    let g = LibraryStore(fileURL: tmp.appendingPathComponent("g.json"))
    g.toggleFavorite(track("never-played"))
    for _ in 0..<4 { g.recordPlayed(track("often")) }
    g.recordPlayed(track("rare"))
    let now = Date()
    check(g.forgotten(now: now).isEmpty == false && g.forgotten(now: now).map(\.id) == ["never-played"],
          "only never-played favorite qualifies today")
    let later = now.addingTimeInterval(20 * 86_400)
    let ids = g.forgotten(now: later).map(\.id)
    check(ids.first == "often", "after 20 days the often-played song comes first")
    check(!ids.contains("rare"), "rarely played, not favorited song is not listed")

    print("Lyrics: title cleaning")
    func split(_ t: String, _ c: String = "Chan") -> (String?, String) { LyricsAPI.split(track("x", t, c)) }
    check(split("Queen – Bohemian Rhapsody (Official Video Remastered)") == ("Queen", "Bohemian Rhapsody"), "dash + brackets")
    check(split("Daft Punk - Get Lucky (Official Audio) [HD]") == ("Daft Punk", "Get Lucky"), "audio + HD tags")
    check(split("Imagine", "John Lennon - Topic") == ("John Lennon", "Imagine"), "channel as artist fallback")
    check(split("Song | Artist Live").0 == "Song", "pipe separator")

    print("Lyrics: synced parsing")
    let lrc = "[ar:Queen]\n[00:12.50] Is this the real life?\n[00:07.13]First\n[01:02.00]\n[00:30.00][01:30.00]Chorus"
    let lines = LyricsAPI.parseLRC(lrc)
    check(lines.count == 5, "5 timed lines, metadata tag ignored (got \(lines.count))")
    check(lines.map(\.time) == lines.map(\.time).sorted(), "sorted by time")
    check(lines.first?.text == "First" && abs((lines.first?.time ?? 0) - 7.13) < 0.001, "first line and time")
    check(lines.contains { $0.text == "♪" }, "empty line shown as ♪")
    check(lines.filter { $0.text == "Chorus" }.count == 2, "repeated timestamps expand")

    print("Links")
    func isPlaylist(_ s: String, _ id: String) -> Bool { if case .playlist(let p)? = YouTubeAPI.parseLink(s) { return p == id }; return false }
    func isVideo(_ s: String, _ id: String) -> Bool { if case .video(let v)? = YouTubeAPI.parseLink(s) { return v == id }; return false }
    check(isPlaylist("https://www.youtube.com/playlist?list=PL123abc", "PL123abc"), "playlist link")
    check(isVideo("https://www.youtube.com/watch?v=fJ9rUzIMcZQ", "fJ9rUzIMcZQ"), "video link")
    check(isVideo("https://youtu.be/fJ9rUzIMcZQ", "fJ9rUzIMcZQ"), "short link")
    check(isPlaylist("https://www.youtube.com/watch?v=abc&list=PL999", "PL999"), "video inside playlist -> playlist")
    check(YouTubeAPI.parseLink("queen bohemian rhapsody") == nil, "plain text is not a link")

    print("Security: ids, pictures, backups")
    check(Track.validID("fJ9rUzIMcZQ") && Track.validID("a_b-C9"), "normal video ids are accepted")
    check(!Track.validID("x');alert(1);//") && !Track.validID("") && !Track.validID(String(repeating: "a", count: 65)), "script-like or oversized ids are rejected")
    check(Track.trustedThumbnail(URL(string: "https://i.ytimg.com/vi/x/mqdefault.jpg")) != nil, "YouTube picture host accepted")
    check(Track.trustedThumbnail(URL(string: "http://i.ytimg.com/vi/x.jpg")) == nil && Track.trustedThumbnail(URL(string: "https://evil.example/x.jpg")) == nil, "other picture hosts / plain http rejected")
    let evil = #"{"version":2,"favorites":[{"id":"ok123456789","title":"t","channel":"c","thumbnail":"https://evil.example/p.png"},{"id":"x');boom();//","title":"bad","channel":"c"}],"playlists":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"L","tracks":[{"id":"bad id","title":"b","channel":"c"}]}]}"#
    let sec = LibraryStore(fileURL: tmp.appendingPathComponent("evil.json"))
    _ = try sec.importData(Data(evil.utf8))
    check(sec.favorites.map(\.id) == ["ok123456789"], "import drops songs with unsafe ids")
    check(sec.favorites.first?.thumbnail == nil, "import drops untrusted picture addresses")
    check(sec.playlists.first?.tracks.isEmpty == true, "unsafe ids are dropped inside lists too")
    check((try? sec.importData(Data(count: 26_000_000))) == nil, "oversized backup file is refused")

    print("Update check")
    check(UpdateCheck.parseVersion("1.2.1") == [1, 2, 1] && UpdateCheck.parseVersion("mac-v1.10.0") == [1, 10, 0], "versions are read, with or without the mac-v prefix")
    check(UpdateCheck.parseVersion("1.2.x") == nil && UpdateCheck.parseVersion("") == nil && UpdateCheck.parseVersion("1..2") == nil && UpdateCheck.parseVersion("1.2.3.4.5") == nil, "malformed versions are rejected")
    check(UpdateCheck.isNewer("1.2.1", than: "1.2.0") && UpdateCheck.isNewer("1.10.0", than: "1.9.9") && UpdateCheck.isNewer("2.0", than: "1.99.99"), "newer versions are detected numerically")
    check(!UpdateCheck.isNewer("1.2.1", than: "1.2.1") && !UpdateCheck.isNewer("1.2", than: "1.2.0") && !UpdateCheck.isNewer("1.2.0", than: "1.2.1"), "same or older is not an update")
    check(!UpdateCheck.isNewer("garbage", than: "1.0.0"), "unreadable version is never an update")
    check(UpdateCheck.isTrusted(URL(string: "https://github.com/ngee/yPlayr/releases/tag/mac-v1.2.1")!), "release page on our repo is trusted")
    check(!UpdateCheck.isTrusted(URL(string: "https://evil.example/ngee/yPlayr/releases/x")!) && !UpdateCheck.isTrusted(URL(string: "http://github.com/ngee/yPlayr/releases/x")!) && !UpdateCheck.isTrusted(URL(string: "https://github.com/someone/else/releases/x")!), "other sites, plain http and other repos are not trusted")
    let feed = #"""
    [{"tag_name":"mac-v9.9.9","html_url":"https://github.com/ngee/yPlayr/releases/tag/mac-v9.9.9","draft":true},
     {"tag_name":"mac-v8.0.0","html_url":"https://github.com/ngee/yPlayr/releases/tag/mac-v8.0.0","prerelease":true},
     {"tag_name":"mac-v7.0.0","html_url":"https://evil.example/ngee/yPlayr/releases/tag/mac-v7.0.0"},
     {"tag_name":"v1.1.3","html_url":"https://github.com/ngee/yPlayr/releases/tag/v1.1.3"},
     {"tag_name":"mac-v1.2.0","html_url":"https://github.com/ngee/yPlayr/releases/tag/mac-v1.2.0","body":"old"},
     {"tag_name":"mac-v1.10.0","html_url":"https://github.com/ngee/yPlayr/releases/tag/mac-v1.10.0","body":"new"},
     {"tag_name":"mac-v1.9.9","html_url":"https://github.com/ngee/yPlayr/releases/tag/mac-v1.9.9"}]
    """#
    let best = UpdateCheck.newest(from: Data(feed.utf8))
    check(best?.version == "1.10.0" && best?.notes == "new", "newest usable Mac release is chosen (drafts, pre-releases, Windows tags and foreign links skipped)")
    check(UpdateCheck.newest(from: Data("not json".utf8)) == nil && UpdateCheck.newest(from: Data("[]".utf8)) == nil, "garbage or empty feed gives no update")

    print("Song lengths")
    check(YouTubeAPI.parseDuration("PT3M45S") == 225, "3:45")
    check(YouTubeAPI.parseDuration("PT1H2M30S") == 3750, "1:02:30")
    check(YouTubeAPI.parseDuration("PT45S") == 45, "45 s")
    check(YouTubeAPI.parseDuration("P0D") == nil && YouTubeAPI.parseDuration(nil) == nil, "bad / missing length")
    let withLen = Track(id: "len1", title: "T", channel: "C", thumbnail: nil, duration: 200)
    let back = try JSONDecoder().decode(Track.self, from: JSONEncoder().encode(withLen))
    check(back.duration == 200, "length survives save and load")
    let old = try JSONDecoder().decode(Track.self, from: Data(#"{"id":"x","title":"t","channel":"c"}"#.utf8))
    check(old.duration == nil, "old backups without a length still load")
    let withCh = Track(id: "c1", title: "T", channel: "C", thumbnail: nil, channelID: "UC123")
    let back2 = try JSONDecoder().decode(Track.self, from: JSONEncoder().encode(withCh))
    check(back2.channelID == "UC123" && old.channelID == nil, "channel id survives save and load; old backups still load")
    let mv = LibraryStore(fileURL: tmp.appendingPathComponent("move.json"))
    _ = mv.createList("one"); _ = mv.createList("two"); _ = mv.createList("three")
    mv.movePlaylists(from: IndexSet(integer: 0), to: 3)
    check(mv.playlists.map { $0.name } == ["two", "three", "one"], "lists can be reordered")
}

MainActor.assumeIsolated { try! run() }
print(failures == 0 ? "\nALL TESTS PASSED" : "\n\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
