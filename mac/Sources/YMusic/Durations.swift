import SwiftUI
import UniformTypeIdentifiers

/// Song lengths for songs saved before lengths were stored. Filled lazily (1 quota unit per 50 songs) and
/// kept in ~/Library/Application Support/YMusic/durations.json. Not part of the library backup.
@MainActor
final class DurationStore: ObservableObject {
    static let shared = DurationStore()
    @Published private(set) var cache: [String: Int] = [:]
    private var asked = Set<String>()

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YMusic", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("durations.json")
    }

    private init() {
        if let d = try? Data(contentsOf: Self.url), let c = try? JSONDecoder().decode([String: Int].self, from: d) { cache = c }
    }

    func seconds(_ t: Track) -> Int? { t.duration ?? cache[t.id] }

    /// Remember lengths we already got with the search results (no extra cost).
    func learn(_ tracks: [Track]) {
        var changed = false
        for t in tracks { if let d = t.duration, cache[t.id] != d { cache[t.id] = d; changed = true } }
        if changed { save() }
    }

    /// Looks up the lengths that are still missing for these songs.
    func fill(_ tracks: [Track], key: String) async {
        learn(tracks)
        let missing = tracks.filter { seconds($0) == nil && !asked.contains($0.id) }.map(\.id)
        guard !missing.isEmpty, !key.isEmpty else { return }
        asked.formUnion(missing)
        if let got = try? await YouTubeAPI.durations(Array(Set(missing)), key: key) {
            for (k, v) in got { cache[k] = v }
            save()
        }
    }

    private func save() { if let d = try? JSONEncoder().encode(cache) { try? d.write(to: Self.url, options: .atomic) } }

    static func format(_ s: Int?) -> String {
        guard let s else { return "" }
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// What is carried when you drag a song onto a list in the sidebar.
struct TrackPayload: Codable, Transferable {
    var track: Track
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
