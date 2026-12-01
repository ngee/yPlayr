import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var keys: KeyStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeStore
    @State private var showAppearance = false

    @State private var query = ""
    @State private var results: [Track] = []
    @State private var searching = false
    @State private var error: String?
    @State private var tab = 0            // 0 results, 1 queue
    enum Mode { case full, mini, shade }
    @State private var mode: Mode = .full
    @State private var pinned = false
    @State private var keyDraft = ""
    @State private var openList: ListRef?
    @State private var confirmDelete: UUID?
    @State private var prompt: Prompt?
    @State private var nameText = ""
    @State private var toast: String?
    @State private var searchMode = 0                 // 0 songs, 1 playlists
    @State private var playlistResults: [PlaylistInfo] = []
    @State private var hiddenCount = 0
    @FocusState private var searchFocused: Bool

    enum Prompt { case newList(Track?), saveQueue, rename(UUID)
        var title: String {
            switch self { case .rename: return "Rename list"; case .saveQueue: return "Save queue as list"; default: return "New list" }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if mode == .shade {
                shadeBar
            } else {
                nowPlaying
                if mode == .full {
                    Divider()
                    if keys.apiKey.isEmpty { keySetup } else { browser }
                    Divider()
                    footer
                }
            }
        }
        .frame(width: mode == .shade ? 340 : 480, height: mode == .full ? 580 : nil)
        .onChange(of: mode) { _, m in player.setVideoHeight(m == .shade ? 28 : PlayerController.videoHeight) }
        .onAppear { player.onNotice = { show($0) } }
        .background(ThemeBackground())
        .background(WindowAccessor { $0.level = pinned ? .floating : .normal })
        .alert(prompt?.title ?? "", isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } })) {
            TextField("Name", text: $nameText)
            Button("Cancel", role: .cancel) { nameText = "" }
            Button("OK") { commitPrompt() }
        }
    }

    // MARK: Now playing (Winamp-style header)

    private var nowPlaying: some View {
        HStack(alignment: .top, spacing: 12) {
            PlayerWebView(controller: player)
                .frame(width: PlayerController.videoWidth, height: PlayerController.videoHeight)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.15)))
                .fixedSize()
                .layoutPriority(1)
            VStack(alignment: .leading, spacing: 6) {
                MarqueeText(text: player.current?.title ?? "Nothing playing", active: player.isPlaying)
                Text(player.current?.channel ?? "Search for a song below")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Visualizer(active: player.isPlaying)
                ProgressSection(player: player, clock: player.clock)
                transport
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .overlay(alignment: .topTrailing) {
            if mode == .mini {
                Button { mode = .full } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.caption)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help("Expand").padding(6)
            }
        }
    }

    /// Winamp-style "windowshade": a thin strip with title and basic controls.
    private var shadeBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PlayerWebView(controller: player)
                    .frame(width: 56, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .fixedSize()
                    .layoutPriority(1)
                MarqueeText(text: player.current?.title ?? "Nothing playing", font: .system(size: 11, weight: .semibold), active: player.isPlaying)
                HStack(spacing: 10) {
                    Button { player.previous() } label: { Image(systemName: "backward.fill") }
                    Button { player.togglePlay() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill") }
                    Button { player.next() } label: { Image(systemName: "forward.fill") }
                    Button { mode = .full } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                        .foregroundStyle(.secondary).help("Expand")
                }
                .buttonStyle(.plain).font(.system(size: 11))
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            ThinProgress(clock: player.clock)
        }
    }

    private var transport: some View {
        HStack(spacing: 10) {
            toggle("shuffle", $player.shuffle)
            Button { player.previous() } label: { Image(systemName: "backward.fill") }
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3)
            }
            Button { player.next() } label: { Image(systemName: "forward.fill") }
            toggle("repeat", $player.repeatAll)
            Spacer()
            Image(systemName: "speaker.fill").font(.caption).foregroundStyle(.secondary)
            Slider(value: $player.volume, in: 0...100).frame(width: 50).controlSize(.mini)
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ icon: String, _ b: Binding<Bool>) -> some View {
        Button { b.wrappedValue.toggle() } label: {
            Image(systemName: icon).foregroundStyle(b.wrappedValue ? theme.color : .secondary)
        }
    }

    // MARK: Browser

    private var browser: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search YouTube music", text: $query)
                    .textFieldStyle(.plain).onSubmit(runSearch).focused($searchFocused)
                if searching { ProgressView().controlSize(.small) }
                Picker("", selection: $searchMode) {
                    Text("Songs").tag(0); Text("Playlists").tag(1)
                }.pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(width: 130)
                .onChange(of: searchMode) { _, _ in if !query.isEmpty { runSearch() } }
            }
            .padding(8).background(.white).clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))

            if searchFocused && !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(suggestions, id: \.self) { q in
                        Button { query = q; searchFocused = false; runSearch() } label: {
                            Label(q, systemImage: "clock.arrow.circlepath").lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    Button("Clear search history") { library.clearSearches() }
                        .buttonStyle(.plain).font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                }
                .padding(8).background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.1)))
            }

            Picker("", selection: $tab) {
                Text("Results").tag(0)
                Text("Queue (\(player.queue.count))").tag(1)
                Text("Lists").tag(2)
                Text("Lyrics").tag(3)
            }.pickerStyle(.segmented).labelsHidden()

            if hiddenCount > 0 && tab == 0 && searchMode == 0 {
                Text("\(hiddenCount) unplayable video\(hiddenCount == 1 ? "" : "s") hidden")
                    .font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let e = error ?? player.message {
                Text(e).font(.caption).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
            }

            if tab == 1 {
                HStack {
                    Toggle("Autoplay similar songs", isOn: $player.autoplay)
                        .toggleStyle(.switch).controlSize(.mini).font(.caption)
                        .help("When the queue ends, add more songs by the same artist")
                    Spacer()
                    if !player.queue.isEmpty {
                        Button { nameText = ""; prompt = .saveQueue } label: {
                            Label("Save queue as list…", systemImage: "square.and.arrow.down")
                        }.controlSize(.small)
                    }
                }
            }

            if tab == 3 {
                LyricsView(player: player, clock: player.clock, track: player.current)
            } else if tab == 2 { listsView } else {
            List {
                if tab == 0 && searchMode == 1 {
                    ForEach(playlistResults) { pl in playlistRow(pl) }
                } else if tab == 0 {
                    ForEach(Array(results.enumerated()), id: \.element.uid) { i, t in
                        row(t, playing: false)
                            .onTapGesture { player.play(results, at: i) }
                    }
                } else {
                    ForEach(Array(player.queue.enumerated()), id: \.element.uid) { i, t in
                        row(t, playing: i == player.index)
                            .onTapGesture { player.playQueue(at: i) }
                    }
                    .onMove { player.moveQueue(from: $0, to: $1) }
                    .onDelete { player.removeFromQueue($0) }
                }
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            }
        }
        .padding(12)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).font(.caption).padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.8), in: Capsule()).foregroundStyle(.white)
                    .padding(.bottom, 14).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
    }

    // MARK: Lists tab

    @ViewBuilder private var listsView: some View {
        listsContent
            .onChange(of: library.favorites.isEmpty) { _, empty in
                if empty && openList == .favorites { openList = nil }   // nothing left to sort: back to the lists
            }
            .confirmationDialog("Delete this list?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
                Button("Delete list", role: .destructive) {
                    if let id = confirmDelete {
                        if openList == .playlist(id) { openList = nil }
                        library.deleteList(id); show("List deleted")
                    }
                    confirmDelete = nil
                }
                Button("Cancel", role: .cancel) { confirmDelete = nil }
            } message: { Text("The songs themselves are not deleted from YouTube.") }
    }

    @ViewBuilder private var listsContent: some View {
        if let ref = openList {
            let tracks = library.tracks(of: ref)
            VStack(spacing: 6) {
                HStack {
                    Button { openList = nil } label: { Label("Lists", systemImage: "chevron.left") }
                        .buttonStyle(.plain)
                    Spacer()
                    Text(library.name(of: ref)).font(.headline).lineLimit(1)
                    Spacer()
                    Button { player.play(tracks, at: 0); tab = 1 } label: { Label("Play", systemImage: "play.fill") }
                        .controlSize(.small).disabled(tracks.isEmpty)
                    Button { tracks.forEach { player.enqueue($0) } } label: { Image(systemName: "text.badge.plus") }
                        .controlSize(.small).help("Add all to queue").disabled(tracks.isEmpty)
                    if case .playlist(let id) = ref {
                        Button(role: .destructive) { confirmDelete = id } label: { Image(systemName: "trash") }
                            .controlSize(.small).help("Delete this list")
                    }
                }
                if tracks.isEmpty {
                    Spacer()
                    Text("Empty. Right-click a song, or press its heart, to add it.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    List {
                        ForEach(Array(tracks.enumerated()), id: \.element.uid) { i, t in
                            row(t, playing: false)
                                .onTapGesture { player.play(tracks, at: i) }
                        }
                        .onMove { library.move(from: $0, to: $1, in: ref) }
                        .onDelete { library.remove(at: $0, from: ref) }
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden)
                }
            }
        } else {
            List {
                Button { openList = .forgotten } label: {
                    Label("Forgotten favorites  (\(library.forgotten().count))", systemImage: "hourglass")
                }.buttonStyle(.plain)
                Button { openList = .recent } label: {
                    Label("Recently played  (\(library.recent.count))", systemImage: "clock")
                }.buttonStyle(.plain)
                Button { openList = .favorites } label: {
                    Label("Favorites  (\(library.favorites.count))", systemImage: "heart.fill")
                        .foregroundStyle(.red)
                }.buttonStyle(.plain)
                ForEach(library.playlists) { pl in
                    Button { openList = .playlist(pl.id) } label: {
                        Label("\(pl.name)  (\(pl.tracks.count))", systemImage: "music.note.list")
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Rename…") { nameText = pl.name; prompt = .rename(pl.id) }
                        Button("Delete", role: .destructive) { confirmDelete = pl.id }
                    }
                }
                Button { nameText = ""; prompt = .newList(nil) } label: {
                    Label("New list…", systemImage: "plus")
                }.buttonStyle(.plain).foregroundStyle(theme.color)
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
        }
    }

    private var suggestions: [String] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return Array(library.searches.filter {
            q.isEmpty || ($0.localizedCaseInsensitiveContains(q) && $0.caseInsensitiveCompare(q) != .orderedSame)
        }.prefix(6))
    }

    private func show(_ text: String) {
        toast = text
        Task { try? await Task.sleep(for: .seconds(2)); if toast == text { toast = nil } }
    }

    private func commitPrompt() {
        let name = nameText; nameText = ""
        switch prompt {
        case .newList(let t):
            library.createList(name, with: t.map { [$0] } ?? [])
            show(t == nil ? "List created" : "Added to new list")
        case .saveQueue:
            library.createList(name, with: player.queue); show("Queue saved as list")
        case .rename(let id): library.rename(id, to: name)
        case nil: break
        }
        prompt = nil
    }

    @ViewBuilder private func trackMenu(_ t: Track) -> some View {
        Button("Add to queue") { player.enqueue(t); show("Added to queue") }
        Button(library.isFavorite(t) ? "Remove from favorites" : "Add to favorites") {
            if !library.toggleFavorite(t) { show("Already in Favorites"); return }
            show(library.isFavorite(t) ? "Added to Favorites" : "Removed from Favorites")
        }
        if tab == 2, let ref = openList, ref != .forgotten,
           let i = library.tracks(of: ref).firstIndex(where: { $0.id == t.id }) {
            Button("Remove from this list", role: .destructive) {
                library.remove(at: IndexSet(integer: i), from: ref); show("Removed")
            }
        }
        Menu("Add to list") {
            ForEach(library.playlists) { pl in
                Button(pl.name) {
                    show(library.add(t, to: pl.id) ? "Added to “\(pl.name)”" : "Already in “\(pl.name)”")
                }
            }
            if !library.playlists.isEmpty { Divider() }
            Button("New list…") { nameText = ""; prompt = .newList(t) }
        }
    }

    private func row(_ t: Track, playing: Bool) -> some View {
        HStack(spacing: 8) {
            AsyncImage(url: t.thumbnail) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.2) }
                .frame(width: 48, height: 36).clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 1) {
                Text(t.title).font(.system(size: 12, weight: playing ? .bold : .regular)).lineLimit(1)
                Text(t.channel).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if playing { Image(systemName: "waveform").foregroundStyle(theme.color) }
            Button { if !library.toggleFavorite(t) { show("Already in Favorites") } } label: {
                Image(systemName: library.isFavorite(t) ? "heart.fill" : "heart")
                    .foregroundStyle(library.isFavorite(t) ? Color.red : Color.secondary)
            }.buttonStyle(.plain).help("Favorite")
            Menu { trackMenu(t) } label: { Image(systemName: "ellipsis.circle").foregroundStyle(.secondary) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Add to list…")
        }
        .contentShape(Rectangle())
        .contextMenu { trackMenu(t) }
    }

    private var keySetup: some View {
        VStack(spacing: 10) {
            Spacer()
            Text("Paste your YouTube API key").font(.headline)
            SecureField("AIzaSy…", text: $keyDraft).textFieldStyle(.roundedBorder).frame(width: 300)
            Button("Save key") { keys.save(keyDraft); keyDraft = "" }.disabled(keyDraft.isEmpty)
            Text("Stored in your macOS Keychain only.").font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Toggle(isOn: $pinned) { Label("Pin", systemImage: "pin") }
                .toggleStyle(.button).controlSize(.small).help("Keep window on top")
            Button { showAppearance.toggle() } label: { Label("Colour", systemImage: "paintpalette") }
                .labelStyle(.iconOnly).controlSize(.small).help("Colour")
                .popover(isPresented: $showAppearance) { AppearanceView() }
            Menu {
                ForEach([15, 30, 45, 60, 90], id: \.self) { m in
                    Button("\(m) minutes") { player.startSleep(minutes: m); show("Sleep timer: \(m) min") }
                }
                Button("After this song") { player.sleepAfterSong(); show("Stops after this song") }
                if player.sleepActive { Divider(); Button("Cancel timer") { player.cancelSleep(); show("Timer cancelled") } }
            } label: { SleepLabel(player: player) }
                .menuStyle(.button).controlSize(.small).fixedSize()
            Spacer()
            Button { mode = .shade } label: { Label("Roll up", systemImage: "chevron.up.square") }
                .labelStyle(.iconOnly).controlSize(.small).help("Roll up to a thin strip")
            Button { mode = .mini } label: { Label("Mini", systemImage: "rectangle.compress.vertical") }
                .labelStyle(.iconOnly).controlSize(.small).help("Mini mode")
        }
        .padding(8)
    }

    // MARK: Actions

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true; error = nil; tab = 0; hiddenCount = 0
        if YouTubeAPI.parseLink(q) == nil { library.recordSearch(q) }
        searchFocused = false
        Task {
            do {
                if let link = YouTubeAPI.parseLink(q) {
                    switch link {
                    case .playlist(let id): await openPlaylist(id, saveAs: nil)
                    case .video(let id):
                        let r = try await YouTubeAPI.video(id, key: keys.apiKey)
                        searchMode = 0; results = r.tracks; hiddenCount = r.hidden
                        if r.tracks.isEmpty { error = "That video can't be played here." }
                    }
                } else if searchMode == 0 {
                    let r = try await YouTubeAPI.search(q, key: keys.apiKey)
                    results = r.tracks; hiddenCount = r.hidden
                } else {
                    playlistResults = try await YouTubeAPI.searchPlaylists(q, key: keys.apiKey)
                }
            } catch { self.error = error.localizedDescription }
            searching = false
        }
    }

    /// Loads every playable track of a YouTube playlist; plays it, or saves it as one of your lists.
    private func openPlaylist(_ id: String, saveAs name: String?) async {
        searching = true; defer { searching = false }
        do {
            let r = try await YouTubeAPI.playlistTracks(id, key: keys.apiKey)
            guard !r.tracks.isEmpty else { error = "No playable songs in that playlist."; return }
            if let name {
                library.createList(name, with: r.tracks)
                show("Saved “\(name)” (\(r.tracks.count) songs)")
            } else {
                player.play(r.tracks, at: 0); tab = 1
                show("Playing \(r.tracks.count) songs" + (r.hidden > 0 ? " (\(r.hidden) hidden)" : ""))
            }
        } catch { self.error = error.localizedDescription }
    }

    private func playlistRow(_ pl: PlaylistInfo) -> some View {
        HStack(spacing: 8) {
            AsyncImage(url: pl.thumbnail) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.2) }
                .frame(width: 48, height: 36).clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 1) {
                Text(pl.title).font(.system(size: 12)).lineLimit(1)
                Text("Playlist · \(pl.channel)").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Menu {
                Button("Play all") { Task { await openPlaylist(pl.id, saveAs: nil) } }
                Button("Save as my list") { Task { await openPlaylist(pl.id, saveAs: pl.title) } }
            } label: { Image(systemName: "ellipsis.circle").foregroundStyle(.secondary) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .contentShape(Rectangle())
        .onTapGesture { Task { await openPlaylist(pl.id, saveAs: nil) } }
    }

}

/// Gives SwiftUI access to the hosting NSWindow (for always-on-top).
struct WindowAccessor: NSViewRepresentable {
    let configure: (NSWindow) -> Void
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ v: NSView, context: Context) {
        DispatchQueue.main.async { if let w = v.window { configure(w) } }
    }
}

/// The seek slider and times: the only view that redraws on every playback tick.
struct ProgressSection: View {
    let player: PlayerController
    @ObservedObject var clock: PlaybackClock

    var body: some View {
        VStack(spacing: 2) {
            Slider(value: Binding(get: { clock.position }, set: { clock.position = $0 }),
                   in: 0...max(clock.duration, 1),
                   onEditingChanged: { editing in
                       player.isSeeking = editing
                       if !editing { player.seek(to: clock.position) }
                   })
                .controlSize(.mini)
            HStack {
                Text(fmt(clock.position)).monospacedDigit()
                Spacer()
                Text(fmt(clock.duration)).monospacedDigit()
            }.font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private func fmt(_ s: Double) -> String {
        let n = Int(max(s, 0)); return String(format: "%d:%02d", n / 60, n % 60)
    }
}

/// Moon icon, with the time left while a sleep timer runs.
struct SleepLabel: View {
    @ObservedObject var player: PlayerController
    var body: some View {
        if let end = player.sleepEndsAt {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let left = max(Int(end.timeIntervalSince(ctx.date)), 0)
                Label(String(format: "%d:%02d", left / 60, left % 60), systemImage: "moon.zzz.fill")
            }
        } else if player.sleepAfterSongArmed {
            Label("End of song", systemImage: "moon.zzz.fill")
        } else {
            Label("Sleep", systemImage: "moon.zzz")
        }
    }
}

/// A hairline progress bar for the rolled-up strip.
struct ThinProgress: View {
    @ObservedObject var clock: PlaybackClock
    @EnvironmentObject var theme: ThemeStore
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.black.opacity(0.08))
                Rectangle().fill(theme.color)
                    .frame(width: g.size.width * min(max(clock.position / max(clock.duration, 1), 0), 1))
            }
        }
        .frame(height: 3)
    }
}
