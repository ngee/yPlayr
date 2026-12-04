import SwiftUI

/// The "Lyrics" tab: synced lyrics follow the song (click a line to jump there).
/// Sync correction per song, shared by the small panel and the full Now Playing page.
@MainActor final class LyricsSync: ObservableObject {
    static let shared = LyricsSync()
    @Published var offsets: [String: Double] = [:]
}

struct LyricsView: View {
    let player: PlayerController
    @ObservedObject var clock: PlaybackClock
    let track: Track?
    var large = false                 // Apple Music style: big text, current line bright, others faded and blurred
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var lang: LanguageStore

    @State private var lyrics: Lyrics?
    @State private var loading = false
    @ObservedObject private var sync = LyricsSync.shared
    private var offset: Double {
        get { track.flatMap { sync.offsets[$0.id] } ?? 0 }
        nonmutating set { if let t = track { sync.offsets[t.id] = newValue } }
    }

    private static var cache: [String: Lyrics] = [:]
    private static var missing: Set<String> = []

    var body: some View {
        VStack(spacing: 6) {
            if track == nil {
                message(L("Play a song to see its lyrics."))
            } else if loading {
                Spacer(); ProgressView(); Spacer()
            } else if let l = lyrics {
                if l.synced.isEmpty { plain(l.plain ?? "") } else { synced(l.synced) }
            } else {
                message(L("No lyrics found for this song."))
            }
        }
        .task(id: track?.id) { await load() }
    }

    private func message(_ s: String) -> some View {
        VStack { Spacer(); Text(s).font(.caption).foregroundStyle(.secondary); Spacer() }.frame(maxWidth: .infinity)
    }

    private func plain(_ s: String) -> some View {
        ScrollView { Text(s).font(.system(size: large ? 22 : 13, weight: large ? .semibold : .regular)).frame(maxWidth: .infinity, alignment: .leading).padding(4) }
    }

    private func synced(_ lines: [LyricLine]) -> some View {
        let now = clock.position + offset
        let idx = lines.lastIndex { $0.time <= now } ?? -1
        return VStack(spacing: 4) {
            HStack {
                Text(L("Lyrics: LRCLIB")).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text(L("Sync")).font(.caption2).foregroundStyle(.secondary)
                Button { offset -= 0.5 } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                Text(String(format: "%+.1fs", offset)).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                Button { offset += 0.5 } label: { Image(systemName: "plus.circle") }.buttonStyle(.plain)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: large ? 22 : 8) {
                        ForEach(lines) { l in
                            let dist = abs(l.id - idx)
                            Text(l.text.isEmpty ? "♪" : l.text)
                                .font(large ? .system(size: 32, weight: .bold)
                                            : .system(size: l.id == idx ? 15 : 13, weight: l.id == idx ? .bold : .regular))
                                .foregroundStyle(large ? Color.primary : (l.id == idx ? theme.color : Color.secondary))
                                .opacity(large ? (l.id == idx ? 1 : max(0.55 - Double(dist) * 0.1, 0.18)) : 1)
                                .blur(radius: large ? min(Double(dist) * 0.9, 3.5) : 0)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(l.id)
                                .contentShape(Rectangle())
                                .onTapGesture { player.seek(to: max(l.time - offset, 0)) }
                                .accessibilityAddTraits(.isButton)
                                .animation(.easeInOut(duration: 0.3), value: idx)
                        }
                    }
                    .padding(.vertical, large ? 160 : 40).padding(.horizontal, large ? 8 : 4)
                }
                .onChange(of: idx) { _, new in
                    guard new >= 0 else { return }
                    withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(new, anchor: .center) }
                }
            }
        }
    }

    private func load() async {
        lyrics = nil
        guard let t = track else { return }
        if let c = Self.cache[t.id] { lyrics = c; return }
        if Self.missing.contains(t.id) { return }
        loading = true
        let result = await LyricsAPI.fetch(t)
        loading = false
        guard track?.id == t.id else { return }      // song changed while loading
        if let result { Self.cache[t.id] = result; lyrics = result } else { Self.missing.insert(t.id) }
    }
}
