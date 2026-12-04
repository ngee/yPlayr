import Foundation

struct Track: Hashable {
    let id: String          // YouTube video id
    let title: String
    let channel: String
    let thumbnail: URL?
    var duration: Int? = nil   // seconds, when known
    var channelID: String? = nil   // YouTube channel, when known (for artist pages)
    let uid = UUID()        // unique per list entry (same song can appear twice)
}
