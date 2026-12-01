import Foundation

struct LyricLine: Identifiable { let id: Int; let time: Double; let text: String }
struct Lyrics { var plain: String?; var synced: [LyricLine] }

/// Lyrics from LRCLIB (https://lrclib.net), a free community database. Only the song title and
/// artist are sent to look them up.
enum LyricsAPI {
    private struct Hit: Decodable { let plainLyrics: String?; let syncedLyrics: String?; let instrumental: Bool? }

    static func fetch(_ t: Track) async -> Lyrics? {
        let (artist, title) = split(t)
        if let artist, let hit: Hit = await get("get", ["artist_name": artist, "track_name": title]),
           let l = make(hit) { return l }
        let q = [artist, title].compactMap { $0 }.joined(separator: " ")
        if let hits: [Hit] = await get("search", ["q": q]) {
            for h in hits { if let l = make(h) { return l } }
        }
        return nil
    }

    private static func make(_ h: Hit) -> Lyrics? {
        if h.instrumental == true { return nil }
        let synced = h.syncedLyrics.map(parseLRC) ?? []
        let plain = h.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines)
        if synced.isEmpty && (plain ?? "").isEmpty { return nil }
        return Lyrics(plain: plain, synced: synced)
    }

    private static func get<T: Decodable>(_ path: String, _ params: [String: String]) async -> T? {
        var c = URLComponents(string: "https://lrclib.net/api/" + path)!
        c.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: c.url!)
        req.setValue("YMusic/1.0 (personal music player)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// "Queen – Bohemian Rhapsody (Official Video)" -> ("Queen", "Bohemian Rhapsody")
    static func split(_ t: Track) -> (String?, String) {
        var s = t.title
        s = s.replacingOccurrences(of: #"\(.*?\)|\[.*?\]|\{.*?\}"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)\b(official( music)? video|official audio|lyric video|lyrics|remastered( \d{4})?|hd|hq|4k)\b"#,
                                   with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
             .trimmingCharacters(in: CharacterSet(charactersIn: " -–—|"))
        for sep in [" - ", " – ", " — ", " | "] {
            if let r = s.range(of: sep) {
                let a = String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                let b = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !a.isEmpty && !b.isEmpty { return (a, b) }
            }
        }
        var ch = t.channel
        for junk in [" - Topic", "VEVO", " Official", "Official "] { ch = ch.replacingOccurrences(of: junk, with: "") }
        ch = ch.trimmingCharacters(in: .whitespaces)
        return (ch.isEmpty ? nil : ch, s)
    }

    static func parseLRC(_ text: String) -> [LyricLine] {
        var raw: [(Double, String)] = []
        for lineSub in text.split(separator: "\n") {
            var rest = Substring(lineSub)
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                let parts = tag.split(separator: ":")
                guard parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]) else { break }
                times.append(m * 60 + sec)
                rest = rest[rest.index(after: close)...]
            }
            let words = String(rest).trimmingCharacters(in: .whitespaces)
            for tm in times { raw.append((tm, words.isEmpty ? "♪" : words)) }
        }
        return raw.sorted { $0.0 < $1.0 }.enumerated().map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }
}

