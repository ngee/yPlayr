import SwiftUI

/// The "Lyrics" tab: synced lyrics follow the song (click a line to jump there).
struct LyricsView: View {
    let player: PlayerController
    @ObservedObject var clock: PlaybackClock
    let track: Track?
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var lang: LanguageStore

    @State private var lyrics: Lyrics?
    @State private var loading = false
    @State private var offset: Double = 0          // manual sync correction (seconds)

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
        ScrollView { Text(s).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading).padding(4) }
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
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(lines) { l in
                            Text(l.text)
                                .font(.system(size: l.id == idx ? 15 : 13, weight: l.id == idx ? .bold : .regular))
                                .foregroundStyle(l.id == idx ? theme.color : Color.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(l.id)
                                .onTapGesture { player.seek(to: max(l.time - offset, 0)) }
                        }
                    }
                    .padding(.vertical, 40).padding(.horizontal, 4)
                }
                .onChange(of: idx) { _, new in
                    guard new >= 0 else { return }
                    withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(new, anchor: .center) }
                }
            }
        }
    }

    private func load() async {
        lyrics = nil; offset = 0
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
