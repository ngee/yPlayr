import SwiftUI
import NaturalLanguage
import Translation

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
    var large = false                 // large style: big text, current line bright, others faded and blurred
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var lang: LanguageStore

    @State private var lyrics: Lyrics?
    @State private var loading = false
    @State private var foreign: Locale.Language?        // set only when the lyrics are NOT English
    @State private var showTranslation = false
    @State private var translations: [Int: String] = [:]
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
                translateBar(l)
                if l.synced.isEmpty { plain(l.plain ?? "") } else { synced(l.synced) }
            } else {
                message(L("No lyrics found for this song."))
            }
        }
        .task(id: track?.id) { await load() }
        .background {
            if #available(macOS 15.0, *), showTranslation, let src = foreign, let l = lyrics {
                TranslatorHost(lines: Self.lines(of: l), source: src, result: $translations).id(track?.id)
            }
        }
    }

    // MARK: Translation (on-device, only for non-English songs)

    /// (line number, text) pairs: synced lines use their own index, plain lyrics are split by line.
    static func lines(of l: Lyrics) -> [(Int, String)] {
        if !l.synced.isEmpty { return l.synced.map { ($0.id, $0.text) } }
        return (l.plain ?? "").components(separatedBy: "\n").enumerated().map { ($0.offset, $0.element) }
    }

    @ViewBuilder private func translateBar(_ l: Lyrics) -> some View {
        if #available(macOS 15.0, *), foreign != nil {
            HStack {
                Toggle(isOn: $showTranslation) { Text(L("Translate to English")) }
                    .toggleStyle(.switch).controlSize(.mini).font(.caption2)
                    .accessibilityLabel(L("Translate lyrics to English"))
                Spacer()
            }
        }
    }

    private func detectForeign(_ l: Lyrics) -> Locale.Language? {
        let text = Self.lines(of: l).map(\.1).joined(separator: "\n")
        let rec = NLLanguageRecognizer()
        rec.processString(text)
        guard let dom = rec.dominantLanguage, dom != .english, dom != .undetermined,
              (rec.languageHypotheses(withMaximum: 1)[dom] ?? 0) > 0.5 else { return nil }
        return Locale.Language(identifier: dom.rawValue)
    }

    private func message(_ s: String) -> some View {
        VStack { Spacer(); Text(s).font(.caption).foregroundStyle(.secondary); Spacer() }.frame(maxWidth: .infinity)
    }

    private func plain(_ s: String) -> some View {
        let rows = s.components(separatedBy: "\n").enumerated().map { ($0.offset, $0.element) }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(rows, id: \.0) { i, text in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(text.isEmpty ? " " : text).font(.system(size: 13))
                        if showTranslation, let t = translations[i], t != text {
                            Text(t).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.padding(4)
        }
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
                            VStack(alignment: .leading, spacing: 2) {
                            Text(l.text.isEmpty ? "♪" : l.text)
                                .font(large ? .system(size: 32, weight: .bold)
                                            : .system(size: l.id == idx ? 15 : 13, weight: l.id == idx ? .bold : .regular))
                                .foregroundStyle(large ? Color.primary : (l.id == idx ? theme.color : Color.secondary))
                            if showTranslation, let t = translations[l.id], t != l.text {
                                Text(t).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            }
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
        lyrics = nil; foreign = nil; showTranslation = false; translations = [:]
        guard let t = track else { return }
        if let c = Self.cache[t.id] { lyrics = c; foreign = detectForeign(c); return }
        if Self.missing.contains(t.id) { return }
        loading = true
        let result = await LyricsAPI.fetch(t)
        loading = false
        guard track?.id == t.id else { return }      // song changed while loading
        if let result { Self.cache[t.id] = result; lyrics = result; foreign = detectForeign(result) } else { Self.missing.insert(t.id) }
    }
}

/// Invisible helper that runs Apple's on-device translation (the first use of a language may ask macOS
/// to download its language pack). Nothing is sent to any server.
@available(macOS 15.0, *)
private struct TranslatorHost: View {
    let lines: [(Int, String)]
    let source: Locale.Language
    @Binding var result: [Int: String]
    @State private var config: TranslationSession.Configuration?

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .translationTask(config) { session in
                let reqs = lines.filter { !$0.1.trimmingCharacters(in: .whitespaces).isEmpty }
                    .map { TranslationSession.Request(sourceText: $0.1, clientIdentifier: String($0.0)) }
                guard !reqs.isEmpty else { return }
                do {
                    let responses = try await session.translations(from: reqs)
                    var out: [Int: String] = [:]
                    for r in responses { if let id = r.clientIdentifier.flatMap(Int.init) { out[id] = r.targetText } }
                    result = out
                } catch { /* language pack declined or unavailable: leave lyrics untranslated */ }
            }
            .onAppear { config = .init(source: source, target: Locale.Language(identifier: "en")) }
    }
}
