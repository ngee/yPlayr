import SwiftUI   // for move(fromOffsets:) / remove(atOffsets:)

extension Track: Codable {
    enum CodingKeys: String, CodingKey { case id, title, channel, thumbnail, duration, channelID }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  title: try c.decode(String.self, forKey: .title),
                  channel: try c.decode(String.self, forKey: .channel),
                  thumbnail: Track.trustedThumbnail(try c.decodeIfPresent(URL.self, forKey: .thumbnail)),
                  duration: try c.decodeIfPresent(Int.self, forKey: .duration),
                  channelID: try c.decodeIfPresent(String.self, forKey: .channelID))
    }
    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(title, forKey: .title)
        try c.encode(channel, forKey: .channel); try c.encodeIfPresent(thumbnail, forKey: .thumbnail)
        try c.encodeIfPresent(duration, forKey: .duration)
        try c.encodeIfPresent(channelID, forKey: .channelID)
    }
}

struct Playlist: Codable, Identifiable {
    var id = UUID()
    var name: String
    var tracks: [Track] = []
}

/// Which list is open in the Lists tab.
enum ListRef: Hashable { case favorites, recent, forgotten, playlist(UUID) }

struct PlayStat: Codable { var track: Track; var count: Int; var last: Date }

/// Favorites, named lists, recently played and search history.
/// Saved to ~/Library/Application Support/YMusic/library.json (the same format is used for backups).
@MainActor
final class LibraryStore: ObservableObject {
    @Published var favorites: [Track] = [] { didSet { save() } }
    @Published var playlists: [Playlist] = [] { didSet { save() } }
    @Published var recent: [Track] = [] { didSet { save() } }
    @Published var searches: [String] = [] { didSet { save() } }
    @Published private(set) var stats: [String: PlayStat] = [:] { didSet { save() } }

    private struct Disk: Codable {
        var version: Int? = 2
        var favorites: [Track]
        var playlists: [Playlist]
        var recent: [Track]?
        var searches: [String]?
        var stats: [PlayStat]?
    }

    static var defaultFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YMusic", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("library.json")
    }

    private let fileURL: URL
    private var loading = true

    /// `fileURL` is only overridden by the self-test, so it never touches your real library.
    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL
        if let data = try? Data(contentsOf: self.fileURL),
           let d = try? JSONDecoder().decode(Disk.self, from: data) {
            let d = Self.sane(d)
            favorites = d.favorites; playlists = d.playlists
            recent = d.recent ?? []; searches = d.searches ?? []
            stats = Dictionary((d.stats ?? []).map { ($0.track.id, $0) }, uniquingKeysWith: { a, _ in a })
        }
        loading = false
    }

    /// Drops songs with an invalid video id and caps sizes, so a damaged or tampered file cannot do harm.
    private static func sane(_ disk: Disk) -> Disk {
        var d = disk
        d.favorites = Array(d.favorites.filter(\.hasValidID).prefix(20_000))
        d.playlists = Array(d.playlists.prefix(500)).map { p in
            var p = p; p.name = String(p.name.prefix(200)); p.tracks = Array(p.tracks.filter(\.hasValidID).prefix(20_000)); return p
        }
        d.recent = d.recent.map { Array($0.filter(\.hasValidID).prefix(100)) }
        d.searches = d.searches.map { Array($0.prefix(30).map { String($0.prefix(200)) }) }
        d.stats = d.stats.map { Array($0.filter { $0.track.hasValidID }.prefix(2_000)) }
        return d
    }

    private func save() {
        guard !loading else { return }
        guard let data = try? JSONEncoder().encode(snapshot()) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func snapshot() -> Disk {
        Disk(favorites: favorites, playlists: playlists, recent: recent, searches: searches, stats: Array(stats.values))
    }

    // MARK: Backup / restore

    func exportData() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(snapshot())
    }

    /// Merges a backup into the current library (nothing is deleted). Returns a human summary.
    func importData(_ data: Data) throws -> String {
        guard data.count <= 25_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let d = Self.sane(try JSONDecoder().decode(Disk.self, from: data))
        loading = true; defer { loading = false; save() }
        var newFavs = 0, newLists = 0, newSongs = 0
        for t in d.favorites where !favorites.contains(where: { $0.id == t.id }) { favorites.append(t); newFavs += 1 }
        for p in d.playlists {
            if let i = playlists.firstIndex(where: { $0.id == p.id }) {
                let have = Set(playlists[i].tracks.map(\.id))
                let add = p.tracks.filter { !have.contains($0.id) }
                playlists[i].tracks += add; newSongs += add.count
            } else { playlists.append(p); newLists += 1 }
        }
        for t in d.recent ?? [] where !recent.contains(where: { $0.id == t.id }) { recent.append(t) }
        for s in d.searches ?? [] where !searches.contains(s) { searches.append(s) }
        for st in d.stats ?? [] {
            if var mine = stats[st.track.id] { mine.count = max(mine.count, st.count); mine.last = max(mine.last, st.last); stats[st.track.id] = mine }
            else { stats[st.track.id] = st }
        }
        recent = Array(recent.prefix(100)); searches = Array(searches.prefix(30))
        return L("Added %lld lists, %lld favorites and %lld songs to existing lists.", newLists, newFavs, newSongs)
    }

    // MARK: History

    func recordSearch(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        searches.removeAll { $0.caseInsensitiveCompare(t) == .orderedSame }
        searches.insert(t, at: 0)
        if searches.count > 30 { searches.removeLast(searches.count - 30) }
    }
    func clearSearches() { searches = [] }

    func recordPlayed(_ t: Track) {
        recent.removeAll { $0.id == t.id }
        recent.insert(t, at: 0)
        if recent.count > 100 { recent.removeLast(recent.count - 100) }
        var st = stats[t.id] ?? PlayStat(track: t, count: 0, last: Date())
        st.count += 1; st.last = Date(); st.track = t
        stats[t.id] = st
        if stats.count > 500 {   // keep the file small: drop the oldest rarely-played songs
            let drop = stats.values.filter { $0.count < 3 }.sorted { $0.last < $1.last }.prefix(stats.count - 500)
            for d in drop { stats[d.track.id] = nil }
        }
    }

    /// Songs you loved but haven't played lately: played 3+ times (or favorited) and not heard for `days`.
    func forgotten(now: Date = Date(), days: Int = 14) -> [Track] {
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        var out: [(Track, Int)] = []
        var seen = Set<String>()
        for s in stats.values where s.count >= 3 && s.last < cutoff { out.append((s.track, s.count)); seen.insert(s.track.id) }
        for f in favorites where !seen.contains(f.id) {
            if let s = stats[f.id] { if s.last < cutoff { out.append((f, s.count)) } }
            else { out.append((f, 0)) }
        }
        return out.sorted { $0.1 > $1.1 }.prefix(50).map(\.0)
    }

    // MARK: Favorites
    func isFavorite(_ t: Track) -> Bool { favorites.contains { $0.id == t.id } }
    /// Same video id, or the same title + channel uploaded under another id.
    static func sameSong(_ a: Track, _ b: Track) -> Bool {
        func key(_ t: Track) -> String { (t.title + "|" + t.channel).lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
        return a.id == b.id || key(a) == key(b)
    }
    /// Toggles the favorite. Returns false (and changes nothing) if the song is a duplicate of one already saved.
    @discardableResult
    func toggleFavorite(_ t: Track) -> Bool {
        if let i = favorites.firstIndex(where: { $0.id == t.id }) { favorites.remove(at: i); return true }
        if favorites.contains(where: { Self.sameSong($0, t) }) { return false }
        favorites.insert(t, at: 0); return true
    }

    // MARK: Lists
    @discardableResult
    func createList(_ name: String, with tracks: [Track] = []) -> UUID {
        let n = name.trimmingCharacters(in: .whitespaces)
        let p = Playlist(name: n.isEmpty ? "New list" : n, tracks: tracks)
        playlists.append(p)
        unfavorite(tracks)
        return p.id
    }
    func rename(_ id: UUID, to name: String) {
        if let i = playlists.firstIndex(where: { $0.id == id }), !name.trimmingCharacters(in: .whitespaces).isEmpty {
            playlists[i].name = name
        }
    }
    func deleteList(_ id: UUID) { playlists.removeAll { $0.id == id } }
    /// Adds a song to a list. Returns false if the list already has it (it still leaves Favorites).
    @discardableResult
    func add(_ t: Track, to id: UUID) -> Bool {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return false }
        defer { unfavorite([t]) }
        if playlists[i].tracks.contains(where: { Self.sameSong($0, t) }) { return false }
        playlists[i].tracks.append(t); return true
    }
    /// Favorites is the "unsorted" pile: once a song is filed into a list it leaves Favorites.
    private func unfavorite(_ tracks: [Track]) {
        let ids = Set(tracks.map(\.id))
        if favorites.contains(where: { ids.contains($0.id) }) { favorites.removeAll { ids.contains($0.id) } }
    }

    func name(of ref: ListRef) -> String {
        switch ref {
        case .favorites: return L("Favorites")
        case .recent: return L("Recently played")
        case .forgotten: return L("Forgotten favorites")
        case .playlist(let id): return playlists.first { $0.id == id }?.name ?? L("List")
        }
    }
    func tracks(of ref: ListRef) -> [Track] {
        switch ref {
        case .favorites: return favorites
        case .recent: return recent
        case .forgotten: return forgotten()
        case .playlist(let id): return playlists.first { $0.id == id }?.tracks ?? []
        }
    }
    /// Reorder your lists (sidebar drag).
    func movePlaylists(from: IndexSet, to: Int) { playlists.move(fromOffsets: from, toOffset: to) }

    func remove(at offsets: IndexSet, from ref: ListRef) {
        switch ref {
        case .favorites: favorites.remove(atOffsets: offsets)
        case .recent: recent.remove(atOffsets: offsets)
        case .forgotten: break
        case .playlist(let id):
            if let i = playlists.firstIndex(where: { $0.id == id }) { playlists[i].tracks.remove(atOffsets: offsets) }
        }
    }
    func move(from: IndexSet, to: Int, in ref: ListRef) {
        switch ref {
        case .favorites: favorites.move(fromOffsets: from, toOffset: to)
        case .recent, .forgotten: break                       // these lists are ordered automatically
        case .playlist(let id):
            if let i = playlists.firstIndex(where: { $0.id == id }) { playlists[i].tracks.move(fromOffsets: from, toOffset: to) }
        }
    }
}
