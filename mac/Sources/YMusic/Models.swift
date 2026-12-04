import Foundation

struct Track: Hashable {
    let id: String          // YouTube video id
    let title: String
    let channel: String
    let thumbnail: URL?
    var duration: Int? = nil   // seconds, when known
    var channelID: String? = nil   // YouTube channel, when known (for artist pages)
    /// A real YouTube video id is 11 characters of A-Z a-z 0-9 _ - (we allow up to 64). Anything else (for example from a
    /// tampered backup) is rejected, because the id is placed into the player's JavaScript.
    static func validID(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.count <= 64 && s.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || $0 == 95 || $0 == 45 }
    }
    var hasValidID: Bool { Track.validID(id) }
    /// Pictures are only ever loaded from YouTube's image hosts (a backup cannot make the app fetch other addresses).
    static func trustedThumbnail(_ u: URL?) -> URL? {
        guard let u, u.scheme == "https", let h = u.host?.lowercased() else { return nil }
        return (h.hasSuffix(".ytimg.com") || h == "ytimg.com" || h.hasSuffix(".ggpht.com") || h.hasSuffix(".googleusercontent.com")) ? u : nil
    }
    let uid = UUID()        // unique per list entry (same song can appear twice)
}
