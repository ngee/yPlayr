import Foundation

enum YouTubeAPIError: LocalizedError {
    case noKey, http(String)
    var errorDescription: String? {
        switch self {
        case .noKey: return L("Add your YouTube API key first.")
        case .http(let m): return m
        }
    }
}

enum SearchLink { case playlist(String), video(String) }

/// Videos that failed to play (blocked embedding etc.) are remembered and hidden from later searches.
enum Blocklist {
    private static let key = "blockedVideoIDs"
    static var ids: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func add(_ id: String) {
        var s = ids; s.insert(id)
        UserDefaults.standard.set(Array(s), forKey: key)
    }
}

enum YouTubeAPI {
    private static let base = "https://www.googleapis.com/youtube/v3/"
    private static var region: String { Locale.current.region?.identifier ?? "US" }

    // MARK: Link parsing (paste a YouTube URL into the search field)

    static func parseLink(_ text: String) -> SearchLink? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: t), let host = url.host,
              host.contains("youtube.com") || host.contains("youtu.be") else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let l = items.first(where: { $0.name == "list" })?.value, !l.isEmpty { return .playlist(l) }
        if let v = items.first(where: { $0.name == "v" })?.value, !v.isEmpty { return .video(v) }
        if host.contains("youtu.be"), url.lastPathComponent.count > 5 { return .video(url.lastPathComponent) }
        return nil
    }

    // MARK: Public calls

    /// Songs. `hidden` = how many results were dropped because they can't be played here.
    static func search(_ query: String, key: String) async throws -> (tracks: [Track], hidden: Int) {
        struct R: Decodable { struct I: Decodable { struct ID: Decodable { let videoId: String? }; let id: ID }; let items: [I]? }
        let r: R = try await get("search", key: key, [
            "part": "id", "q": query, "type": "video", "videoCategoryId": "10",
            "videoEmbeddable": "true", "maxResults": "30"])
        let ids = (r.items ?? []).compactMap { $0.id.videoId }
        let tracks = try await playable(ids, key: key)
        return (tracks, ids.count - tracks.count)
    }

    /// All playable tracks of a playlist (up to 200).
    static func playlistTracks(_ playlistID: String, key: String) async throws -> (tracks: [Track], hidden: Int) {
        struct R: Decodable {
            struct I: Decodable { struct S: Decodable { struct Res: Decodable { let videoId: String? }; let resourceId: Res }; let snippet: S }
            let items: [I]?; let nextPageToken: String?
        }
        var ids: [String] = []
        var token: String?
        for _ in 0..<4 {
            var p = ["part": "snippet", "playlistId": playlistID, "maxResults": "50"]
            if let token { p["pageToken"] = token }
            let r: R = try await get("playlistItems", key: key, p)
            ids += (r.items ?? []).compactMap { $0.snippet.resourceId.videoId }
            token = r.nextPageToken
            if token == nil { break }
        }
        let tracks = try await playable(ids, key: key)
        return (tracks, ids.count - tracks.count)
    }

    static func video(_ id: String, key: String) async throws -> (tracks: [Track], hidden: Int) {
        let t = try await playable([id], key: key)
        return (t, 1 - t.count)
    }

    // MARK: Playability filter (videos.list, 1 quota unit per 50 videos)

    private static func playable(_ ids: [String], key: String) async throws -> [Track] {
        struct R: Decodable {
            struct I: Decodable {
                struct S: Decodable { let title: String; let channelTitle: String; let channelId: String?; let thumbnails: Thumbs }
                struct St: Decodable { let embeddable: Bool?; let privacyStatus: String? }
                struct CD: Decodable {
                    struct RR: Decodable { let allowed: [String]?; let blocked: [String]? }
                    struct CR: Decodable { let ytRating: String? }
                    let regionRestriction: RR?; let contentRating: CR?; let duration: String?
                }
                let id: String; let snippet: S; let status: St; let contentDetails: CD
            }
            let items: [I]?
        }
        let blocked = Blocklist.ids
        let wanted = ids.filter { !blocked.contains($0) }
        var byID: [String: Track] = [:]
        for chunk in stride(from: 0, to: wanted.count, by: 50) {
            let part = wanted[chunk..<min(chunk + 50, wanted.count)].joined(separator: ",")
            let r: R = try await get("videos", key: key, ["part": "snippet,status,contentDetails", "id": part])
            for i in r.items ?? [] {
                if i.status.embeddable == false { continue }
                if let p = i.status.privacyStatus, p == "private" { continue }
                if i.contentDetails.contentRating?.ytRating == "ytAgeRestricted" { continue }
                if let rr = i.contentDetails.regionRestriction {
                    if rr.blocked?.contains(region) == true { continue }
                    if let allowed = rr.allowed, !allowed.contains(region) { continue }
                }
                byID[i.id] = Track(id: i.id, title: decode(i.snippet.title), channel: decode(i.snippet.channelTitle),
                                   thumbnail: i.snippet.thumbnails.url, duration: parseDuration(i.contentDetails.duration),
                                   channelID: i.snippet.channelId)
            }
        }
        return wanted.compactMap { byID[$0] }
    }

    /// ISO 8601 duration ("PT1H2M30S", "PT3M45S", "PT45S") to seconds.
    static func parseDuration(_ s: String?) -> Int? {
        guard let s, s.hasPrefix("PT") else { return nil }
        var total = 0, num = 0
        for ch in s.dropFirst(2) {
            if let d = ch.wholeNumberValue { num = num * 10 + d; continue }
            switch ch { case "H": total += num * 3600; case "M": total += num * 60; case "S": total += num; default: return nil }
            num = 0
        }
        return total
    }

    /// Lengths of videos we only know by id (older saved songs). 1 quota unit per 50 videos.
    static func durations(_ ids: [String], key: String) async throws -> [String: Int] {
        struct R: Decodable { struct I: Decodable { struct CD: Decodable { let duration: String? }; let id: String; let contentDetails: CD }; let items: [I]? }
        var out: [String: Int] = [:]
        for chunk in stride(from: 0, to: ids.count, by: 50) {
            let part = ids[chunk..<min(chunk + 50, ids.count)].joined(separator: ",")
            let r: R = try await get("videos", key: key, ["part": "contentDetails", "id": part])
            for i in r.items ?? [] { if let d = parseDuration(i.contentDetails.duration) { out[i.id] = d } }
        }
        return out
    }

    // MARK: Artist pages

    struct ArtistInfo { let name: String; let image: URL?; let subscribers: Int? }

    /// Channel of a video we only know by id (older saved songs). 1 quota unit.
    static func channelID(ofVideo id: String, key: String) async throws -> String? {
        struct R: Decodable { struct I: Decodable { struct S: Decodable { let channelId: String? }; let snippet: S }; let items: [I]? }
        let r: R = try await get("videos", key: key, ["part": "snippet", "id": id])
        return r.items?.first?.snippet.channelId
    }

    /// Name, picture and follower count of a channel. 1 quota unit.
    static func artistInfo(_ channelID: String, key: String) async throws -> ArtistInfo? {
        struct R: Decodable {
            struct I: Decodable {
                struct S: Decodable { let title: String; let thumbnails: Thumbs }
                struct St: Decodable { let subscriberCount: String?; let hiddenSubscriberCount: Bool? }
                let snippet: S; let statistics: St?
            }
            let items: [I]?
        }
        let r: R = try await get("channels", key: key, ["part": "snippet,statistics", "id": channelID])
        guard let i = r.items?.first else { return nil }
        let subs = i.statistics?.hiddenSubscriberCount == true ? nil : i.statistics?.subscriberCount.flatMap(Int.init)
        return ArtistInfo(name: decode(i.snippet.title), image: i.snippet.thumbnails.url, subscribers: subs)
    }

    /// The most viewed playable videos of a channel (one search: 100 quota units, like a normal search).
    static func channelTop(_ channelID: String, key: String) async throws -> (tracks: [Track], hidden: Int) {
        struct R: Decodable { struct I: Decodable { struct ID: Decodable { let videoId: String? }; let id: ID }; let items: [I]? }
        let r: R = try await get("search", key: key, [
            "part": "id", "channelId": channelID, "type": "video", "order": "viewCount",
            "videoEmbeddable": "true", "maxResults": "30"])
        let ids = (r.items ?? []).compactMap { $0.id.videoId }
        let tracks = try await playable(ids, key: key)
        return (tracks, ids.count - tracks.count)
    }

    // MARK: Plumbing

    private struct Thumbs: Decodable {
        struct T: Decodable { let url: String }
        let medium: T?; let `default`: T?
        var url: URL? { URL(string: (medium ?? `default`)?.url ?? "") }
    }
    private struct APIErr: Decodable { struct E: Decodable { let message: String }; let error: E? }

    private static func get<T: Decodable>(_ path: String, key: String, _ params: [String: String]) async throws -> T {
        guard !key.isEmpty else { throw YouTubeAPIError.noKey }
        var c = URLComponents(string: base + path)!
        c.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        // The key travels in a header, not in the address, so it never ends up in URL caches or logs.
        var req = URLRequest(url: c.url!)
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        let (data, _) = try await URLSession.shared.data(for: req)
        if let e = try? JSONDecoder().decode(APIErr.self, from: data), let m = e.error?.message {
            throw YouTubeAPIError.http(m)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func decode(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&")
         .replacingOccurrences(of: "&#39;", with: "'")
         .replacingOccurrences(of: "&quot;", with: "\"")
         .replacingOccurrences(of: "&lt;", with: "<")
         .replacingOccurrences(of: "&gt;", with: ">")
    }
}
