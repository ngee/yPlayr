import Foundation

/// Looks on GitHub for a newer Mac release (tags `mac-v<version>`; the "Latest" label belongs to Windows).
/// Nothing is downloaded or run: the app can only ever point you at a release page on github.com/ngee/yPlayr.
enum UpdateCheck {
    struct Release: Equatable {
        let version: String      // "1.2.2"
        let tag: String          // "mac-v1.2.2"
        let url: URL             // release page on github.com
        let notes: String
    }

    enum Outcome: Equatable {
        case upToDate(String)
        case available(Release)
        case failed
    }

    static let repo = "ngee/yPlayr"
    static let tagPrefix = "mac-v"

    /// The version of the running app.
    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    // MARK: Pure logic (no network; covered by the self-test)

    /// "1.2.1" or "mac-v1.2.1" -> [1, 2, 1]. Only digits and dots, one to four parts.
    static func parseVersion(_ s: String) -> [Int]? {
        let t = s.hasPrefix(tagPrefix) ? String(s.dropFirst(tagPrefix.count)) : s
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var out: [Int] = []
        for p in parts {
            guard !p.isEmpty, p.count <= 6, p.allSatisfy(\.isASCII), p.allSatisfy(\.isNumber), let n = Int(p) else { return nil }
            out.append(n)
        }
        return out
    }

    /// True when `a` is a higher version than `b` (1.10.0 > 1.9.9; 1.2 equals 1.2.0). Unreadable versions are never newer.
    static func isNewer(_ a: String, than b: String) -> Bool {
        guard var x = parseVersion(a), var y = parseVersion(b) else { return false }
        while x.count < y.count { x.append(0) }
        while y.count < x.count { y.append(0) }
        return x.lexicographicallyPrecedes(y) ? false : x != y
    }

    /// Only release pages on github.com/ngee/yPlayr are ever opened.
    static func isTrusted(_ url: URL) -> Bool {
        url.scheme == "https" && url.host?.lowercased() == "github.com" && url.path.hasPrefix("/\(repo)/releases/")
    }

    /// Picks the newest usable Mac release from GitHub's release list (JSON).
    /// Skips drafts, pre-releases, other platforms' tags, unreadable versions and untrusted links.
    static func newest(from data: Data) -> Release? {
        struct Item: Decodable { let tag_name: String; let html_url: String; let body: String?; let draft: Bool?; let prerelease: Bool? }
        guard let items = try? JSONDecoder().decode([Item].self, from: data) else { return nil }
        var best: Release?
        for i in items {
            guard i.tag_name.hasPrefix(tagPrefix), i.draft != true, i.prerelease != true,
                  parseVersion(i.tag_name) != nil, let url = URL(string: i.html_url), isTrusted(url) else { continue }
            let v = String(i.tag_name.dropFirst(tagPrefix.count))
            if best == nil || isNewer(v, than: best!.version) {
                best = Release(version: v, tag: i.tag_name, url: url, notes: String((i.body ?? "").prefix(4000)))
            }
        }
        return best
    }

    // MARK: Network

    /// Asks GitHub for the release list. No account or key; GitHub sees your IP address, nothing else is sent.
    static func fetchNewest() async -> Release? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=30") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("yPlayr-update-check", forHTTPHeaderField: "User-Agent")     // generic client name
        let cfg = URLSessionConfiguration.ephemeral                              // no cookies, no disk cache
        guard let (data, resp) = try? await URLSession(configuration: cfg).data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return newest(from: data)
    }

    /// Compares the newest Mac release with the running app.
    static func check(current: String = currentVersion) async -> Outcome {
        guard let latest = await fetchNewest() else { return .failed }
        return isNewer(latest.version, than: current) ? .available(latest) : .upToDate(current)
    }
}
