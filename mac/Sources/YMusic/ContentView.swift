import SwiftUI
import AppKit

/// Studio: the full main window: sidebar, toolbar with the now-playing pill, content area, inspector.
/// A song's artist (YouTube channel). `channelID` can be missing for songs saved long ago; it is looked up from the video.
struct ArtistRef: Hashable { var channelID: String?; var videoID: String; var name: String }

enum Page: Hashable {
    case home, search
    case list(ListRef)
    case artist(ArtistRef)
}

struct StudioView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var keys: KeyStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var lang: LanguageStore
    @EnvironmentObject var theme: ThemeStore

    @State private var page: Page = .home
    @State private var askLanguage = Lang.needsChoice
    @State private var showAppearance = false
    @State private var showInspector = false
    @State private var inspectorTab = 0           // 0 up next, 1 lyrics
    @State private var pinned = false
    @StateObject private var updates = UpdateStore()

    @State private var query = ""
    @State private var results: [Track] = []
    @State private var searching = false
    @State private var error: String?
    @State private var hiddenCount = 0
    @State private var keyDraft = ""
    @FocusState private var searchFocused: Bool
    @ObservedObject private var durations = DurationStore.shared
    @State private var artistInfo: YouTubeAPI.ArtistInfo?
    @State private var artistTracks: [Track] = []
    @State private var artistLoading = false
    @State private var artistError: String?
    private static var artistCache: [String: (YouTubeAPI.ArtistInfo?, [Track])] = [:]

    @State private var confirmDelete: UUID?
    @State private var prompt: Prompt?
    @State private var nameText = ""
    @State private var toast: String?

    enum Prompt { case newList(Track?), saveQueue, rename(UUID)
        var title: String {
            switch self { case .rename: return L("Rename list"); case .saveQueue: return L("Save queue as list"); default: return L("New list") }
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { player.shuffle.toggle() } label: { Image(systemName: "shuffle").foregroundStyle(player.shuffle ? theme.color : .primary) }
                    .accessibilityLabel(L("Shuffle")).accessibilityValue(player.shuffle ? L("On") : L("Off"))
                Button { player.previous() } label: { Image(systemName: "backward.fill") }
                    .accessibilityLabel(L("Previous Song"))
                Button { player.togglePlay() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill") }
                    .accessibilityLabel(player.isPlaying ? L("Pause") : L("Play"))
                Button { player.next() } label: { Image(systemName: "forward.fill") }
                    .accessibilityLabel(L("Next Song"))
                Button { player.cycleRepeat() } label: {
                    Image(systemName: player.repeatOne ? "repeat.1" : "repeat").foregroundStyle(player.repeatMode == .off ? Color.primary : theme.color)
                }
                .help(L("Repeat") + ": " + player.repeatMode.label)
                .accessibilityLabel(L("Repeat")).accessibilityValue(player.repeatMode.label)
            }
            ToolbarItem(placement: .principal) {
                NowPlayingPill(player: player, clock: player.clock, openArtist: { if let t = player.current { openArtist(t) } })
                    .frame(minWidth: 180, idealWidth: 340, maxWidth: 520)
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink { Image(systemName: "gearshape") }
                    .help(L("Settings") + " (⌘,)").accessibilityLabel(L("Settings"))
            }
            ToolbarItemGroup(placement: .primaryAction) {
                HStack(spacing: 4) {
                    Image(systemName: "speaker.fill").font(.caption).foregroundStyle(.secondary)
                    Slider(value: $player.volume, in: 0...100).frame(width: 60).controlSize(.small)
                        .accessibilityLabel(L("Volume")).accessibilityValue(L("%lld percent", Int(player.volume)))
                    Image(systemName: "speaker.wave.3.fill").font(.caption).foregroundStyle(.secondary)
                }
                Menu {
                    ForEach([15, 30, 45, 60, 90], id: \.self) { m in
                        Button(L("%lld minutes", m)) { player.startSleep(minutes: m); show(L("Sleep timer: %lld min", m)) }
                    }
                    Button(L("After this song")) { player.sleepAfterSong(); show(L("Stops after this song")) }
                    if player.sleepActive { Divider(); Button(L("Cancel timer")) { player.cancelSleep(); show(L("Timer cancelled")) } }
                } label: { Image(systemName: player.sleepActive ? "moon.zzz.fill" : "moon.zzz") }
                    .help(L("Sleep")).accessibilityLabel(L("Sleep timer")).accessibilityValue(player.sleepActive ? L("Active") : L("Off"))
                Button { if showInspector && inspectorTab == 1 { showInspector = false } else { inspectorTab = 1; showInspector = true } } label: { Image(systemName: "quote.bubble") }
                    .help(L("Lyrics")).keyboardShortcut("l", modifiers: [.command, .option])
                    .accessibilityLabel(L("Lyrics"))
                Button { if showInspector && inspectorTab == 0 { showInspector = false } else { inspectorTab = 0; showInspector = true } } label: { Image(systemName: "list.bullet") }
                    .keyboardShortcut("q", modifiers: [.command, .option])
                    .help(L("Queue (%lld)", player.queue.count))
                    .accessibilityLabel(L("Queue and lyrics panel")).accessibilityValue(showInspector ? L("Shown") : L("Hidden"))
            }
        }
        .inspector(isPresented: $showInspector) {
            inspector.inspectorColumnWidth(min: 260, ideal: 320, max: 420)
        }
        .frame(minWidth: 1000, minHeight: 560)
        .onAppear { player.setVideoHeight(PlayerController.videoHeight) }
        .onAppear { player.onNotice = { show($0) } }
        .task { await updates.checkIfDue() }
        .overlay(alignment: .top) {
            if let r = updates.notice {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(theme.color)
                    Text(L("yPlayr %@ is available", r.version)).font(.callout)
                    Button(L("Download")) { updates.download() }.buttonStyle(.borderedProminent).controlSize(.small)
                    Button { updates.dismiss() } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).help(L("Dismiss")).accessibilityLabel(L("Dismiss"))
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule()).shadow(radius: 4)
                .padding(.top, 10).transition(.opacity)
            }
        }
        .sheet(isPresented: $askLanguage) { LanguagePickerView() }
        .background(WindowAccessor { $0.level = pinned ? .floating : .normal })
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).font(.callout).padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.8), in: Capsule()).foregroundStyle(.white)
                    .padding(.bottom, 24).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
        .alert(prompt?.title ?? "", isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } })) {
            TextField(L("Name"), text: $nameText)
            Button(L("Cancel"), role: .cancel) { nameText = "" }
            Button(L("OK")) { commitPrompt() }
        }
        .confirmationDialog(L("Delete this list?"), isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
            Button(L("Delete list"), role: .destructive) {
                if let id = confirmDelete {
                    if page == .list(.playlist(id)) { page = .home }
                    library.deleteList(id); show(L("List deleted"))
                }
                confirmDelete = nil
            }
            Button(L("Cancel"), role: .cancel) { confirmDelete = nil }
        } message: { Text(L("The songs themselves are not deleted from YouTube.")) }
        .onChange(of: library.favorites.isEmpty) { _, empty in
            if empty && page == .list(.favorites) { page = .home }
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.color)
                TextField("", text: $query, prompt: Text(L("Search YouTube music")).foregroundColor(.primary.opacity(0.6)))
                    .textFieldStyle(.plain).font(.system(size: 14)).focused($searchFocused)
                    .onSubmit { runSearch() }
                    .accessibilityLabel(L("Search"))
                if searching { ProgressView().controlSize(.small) }
                else if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel(L("Clear search"))
                } else if !searchFocused {
                    Text("⌘F").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(searchFocused ? theme.color : Color.primary.opacity(0.22), lineWidth: searchFocused ? 2 : 1))
            .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
            .padding(.leading, 10).padding(.top, 10).padding(.bottom, 6)
            SettingsLink { Image(systemName: "gearshape").font(.title3).foregroundStyle(.secondary) }
                .buttonStyle(.plain).padding(.top, 4).padding(.trailing, 10).padding(.leading, 6)
                .help(L("Settings") + " (⌘,)").accessibilityLabel(L("Settings"))
            }
            .background(Button("") { page = .search; searchFocused = true }.keyboardShortcut("f", modifiers: .command).opacity(0).accessibilityHidden(true))
            List(selection: Binding(get: { page }, set: { if let p = $0 { page = p } })) {
                Section {
                    Label(L("Home"), systemImage: "house").tag(Page.home)
                    Label(L("Search"), systemImage: "magnifyingglass").tag(Page.search)
                }
                Section(L("Library")) {
                    Label(L("Recently played"), systemImage: "clock").tag(Page.list(.recent))
                    Label(L("Favorites"), systemImage: "heart").tag(Page.list(.favorites))
                        .dropDestination(for: TrackPayload.self) { items, _ in
                            for i in items where !library.isFavorite(i.track) { _ = library.toggleFavorite(i.track) }
                            show(L("Added to Favorites")); return !items.isEmpty
                        }
                    Label(L("Forgotten favorites"), systemImage: "hourglass").tag(Page.list(.forgotten))
                }
                Section(L("Lists")) {
                    ForEach(library.playlists) { pl in
                        Label(pl.name, systemImage: "music.note.list").tag(Page.list(.playlist(pl.id)))
                            .contextMenu {
                                Button(L("Rename…")) { nameText = pl.name; prompt = .rename(pl.id) }
                                Button(L("Delete"), role: .destructive) { confirmDelete = pl.id }
                            }
                            .dropDestination(for: TrackPayload.self) { items, _ in
                                for i in items { show(L(library.add(i.track, to: pl.id) ? "Added to “%@”" : "Already in “%@”", pl.name)) }
                                return !items.isEmpty
                            }
                    }
                    .onMove { library.movePlaylists(from: $0, to: $1) }
                    Button { nameText = ""; prompt = .newList(nil) } label: { Label(L("New list…"), systemImage: "plus") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .listStyle(.sidebar)

            // YouTube's official player has to stay visible, so it lives at the bottom of the sidebar,
            // like the artwork in the old Music sidebar.
            VStack(spacing: 6) {
                PlayerWebView(controller: player)
                    .frame(width: PlayerController.videoWidth, height: PlayerController.videoHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12)))
                    .fixedSize()
                HStack(spacing: 10) {
                    Toggle(isOn: $pinned) { Image(systemName: "pin") }.toggleStyle(.button).controlSize(.small).help(L("Keep window on top"))
                        .accessibilityLabel(L("Keep window on top"))
                    Button { showAppearance.toggle() } label: { Image(systemName: "paintpalette") }
                        .controlSize(.small).help(L("Colour")).accessibilityLabel(L("Colour and theme"))
                        .popover(isPresented: $showAppearance) { AppearanceView() }
                    LanguageMenu().menuStyle(.button).controlSize(.small).fixedSize().labelStyle(.iconOnly)
                    Button { if showInspector && inspectorTab == 1 { showInspector = false } else { inspectorTab = 1; showInspector = true } } label: { Image(systemName: "quote.bubble") }
                        .controlSize(.small).help(L("Lyrics")).accessibilityLabel(L("Lyrics"))
                    Button { UIStyle.set(.classic) } label: { Image(systemName: "rectangle.compress.vertical") }
                        .controlSize(.small).help(L("Switch to the small player (⌥⌘1)")).accessibilityLabel(L("Switch to small player view"))
                }
            }
            .padding(10)
        }
    }

    // MARK: Detail

    @ViewBuilder private var detail: some View {
        if keys.apiKey.isEmpty { keySetup } else {
            switch page {
            case .home: homePage
            case .search: searchPage.onAppear { searchFocused = true }
            case .list(let ref): listPage(ref)
            case .artist(let a): artistPage(a)
            }
        }
    }

    private var homePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(L("Home")).font(.largeTitle.bold())
                if library.recent.isEmpty && library.favorites.isEmpty {
                    emptyState(icon: "music.note.house", text: L("Search for a song below"))
                }
                shelf(L("Recently played"), library.recent, ref: .recent)
                shelf(L("Forgotten favorites"), library.forgotten(), ref: .forgotten)
                shelf(L("Favorites"), library.favorites, ref: .favorites)
                if library.playlists.contains(where: { !$0.tracks.isEmpty }) {
                    Divider()
                    Text(L("My lists")).font(.largeTitle.bold())
                    ForEach(library.playlists) { pl in
                        shelf(pl.name, pl.tracks, ref: .playlist(pl.id))
                    }
                }
            }
            .padding(24)
        }
    }

    @ViewBuilder private func shelf(_ title: String, _ tracks: [Track], ref: ListRef) -> some View {
        if !tracks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Button { page = .list(ref) } label: {
                    HStack(spacing: 4) { Text(title).font(.title2.bold()); Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(.secondary) }
                }.buttonStyle(.plain)
                // A wrapping grid instead of a sideways scroller: every card is fully visible and the
                // whole page scrolls up and down. The title above opens the complete list.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 190), spacing: 18, alignment: .top)],
                          alignment: .leading, spacing: 20) {
                    ForEach(Array(tracks.prefix(12).enumerated()), id: \.element.uid) { i, t in
                        card(t) { player.play(tracks, at: i) }
                    }
                }
                if tracks.count > 12 {
                    Button { page = .list(ref) } label: { Text(L("Show all %lld", tracks.count)).font(.callout) }
                        .buttonStyle(.link)
                }
            }
        }
    }

    private func card(_ t: Track, play: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Artwork(url: t.thumbnail, size: 160, radius: 8)
                .overlay(alignment: .bottomLeading) {
                    Button(action: play) {
                        Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(.white)
                            .frame(width: 34, height: 34).background(.black.opacity(0.55), in: Circle())
                    }.buttonStyle(.plain).padding(8).accessibilityHidden(true)
                }
            Text(t.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
            ArtistLink(name: t.channel, size: 12, action: { openArtist(t) })
        }
        .frame(width: 160)
        .contentShape(Rectangle())
        .onTapGesture(perform: play)
        .draggable(TrackPayload(track: t))
        .contextMenu { trackMenu(t, in: nil) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(t.title), \(t.channel)")
        .accessibilityHint(L("Plays this song"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, play)
    }

    // MARK: Artist page

    private func openArtist(_ t: Track) {
        page = .artist(ArtistRef(channelID: t.channelID, videoID: t.id, name: t.channel))
    }

    private func artistPage(_ a: ArtistRef) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 20) {
                Group {
                    if let img = artistInfo?.image {
                        AsyncImage(url: img) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.2) }
                    } else { ZStack { Color.gray.opacity(0.15); Image(systemName: "person.fill").font(.system(size: 50)).foregroundStyle(.secondary) } }
                }
                .frame(width: 150, height: 150).clipShape(Circle())
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(artistInfo?.name ?? a.name).font(.system(size: 30, weight: .bold)).lineLimit(2)
                    if let n = artistInfo?.subscribers {
                        Text(L("%@ subscribers", n.formatted(.number.notation(.compactName)))).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button { player.play(artistTracks, at: 0) } label: { Label(L("Play"), systemImage: "play.fill").frame(minWidth: 70) }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                        Button { player.shuffle = true; player.play(artistTracks.shuffled(), at: 0) } label: { Label(L("Shuffle"), systemImage: "shuffle").frame(minWidth: 70) }
                            .buttonStyle(.bordered).controlSize(.large)
                        Button { artistTracks.forEach { player.enqueue($0) }; show(L("Added to queue")) } label: { Image(systemName: "text.badge.plus") }
                            .buttonStyle(.bordered).controlSize(.large).help(L("Add all to queue"))
                    }.disabled(artistTracks.isEmpty).padding(.top, 6)
                }
                Spacer()
            }
            .padding(24)
            Text(L("Top songs")).font(.title2.bold()).padding(.horizontal, 24).padding(.bottom, 6)
            if let e = artistError { Text(e).font(.callout).foregroundStyle(.red).padding(.horizontal, 24) }
            if artistLoading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if artistTracks.isEmpty {
                emptyState(icon: "person.wave.2", text: artistError == nil ? L("No playable songs in that playlist.") : "")
            } else {
                songList(artistTracks, ref: nil)
            }
        }
        .task(id: a) { await loadArtist(a) }
    }

    private func loadArtist(_ a: ArtistRef) async {
        artistLoading = true; artistError = nil; artistInfo = nil; artistTracks = []
        defer { artistLoading = false }
        do {
            var cid = a.channelID
            if cid == nil { cid = try await YouTubeAPI.channelID(ofVideo: a.videoID, key: keys.apiKey) }
            guard let cid else { artistError = L("That video can't be played here."); return }
            if let c = Self.artistCache[cid] { artistInfo = c.0; artistTracks = c.1; return }
            async let info = YouTubeAPI.artistInfo(cid, key: keys.apiKey)
            let top = try await YouTubeAPI.channelTop(cid, key: keys.apiKey)
            let i = try? await info
            guard page == .artist(a) else { return }          // moved on while loading
            artistInfo = i; artistTracks = top.tracks
            Self.artistCache[cid] = (i, top.tracks)
            durations.learn(top.tracks)
        } catch { artistError = error.localizedDescription }
    }

    private var searchPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(query.isEmpty ? L("Search") : "“\(query)”").font(.largeTitle.bold()).padding([.horizontal, .top], 24).padding(.bottom, 8)
            if let e = error ?? player.message { Text(e).font(.callout).foregroundStyle(.red).padding(.horizontal, 24) }
            if hiddenCount > 0 {
                Text(hiddenCount == 1 ? L("%lld unplayable video hidden", hiddenCount) : L("%lld unplayable videos hidden", hiddenCount))
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 24)
            }
            if searching {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if results.isEmpty {
                VStack(spacing: 8) {
                    emptyState(icon: "magnifyingglass", text: L("Search YouTube music"))
                    ForEach(suggestions, id: \.self) { q in
                        Button { query = q; runSearch() } label: { Label(q, systemImage: "clock.arrow.circlepath") }.buttonStyle(.link)
                    }
                }.frame(maxHeight: .infinity, alignment: .top)
            } else {
                songList(results, ref: nil)
            }
        }
    }

    private func listPage(_ ref: ListRef) -> some View {
        let tracks = library.tracks(of: ref)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 20) {
                Mosaic(tracks: tracks, size: 190)
                VStack(alignment: .leading, spacing: 6) {
                    Text(library.name(of: ref)).font(.system(size: 30, weight: .bold)).lineLimit(2)
                    Text(L("%lld songs", tracks.count)).foregroundStyle(.secondary)
                    HStack {
                        Button { player.play(tracks, at: 0) } label: { Label(L("Play"), systemImage: "play.fill").frame(minWidth: 70) }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                        Button { player.shuffle = true; player.play(tracks.shuffled(), at: 0) } label: { Label(L("Shuffle"), systemImage: "shuffle").frame(minWidth: 70) }
                            .buttonStyle(.bordered).controlSize(.large)
                        Button { tracks.forEach { player.enqueue($0) }; show(L("Added to queue")) } label: { Image(systemName: "text.badge.plus") }
                            .buttonStyle(.bordered).controlSize(.large).help(L("Add all to queue"))
                        if case .playlist(let id) = ref {
                            Button(role: .destructive) { confirmDelete = id } label: { Image(systemName: "trash") }
                                .buttonStyle(.bordered).controlSize(.large).help(L("Delete this list"))
                        }
                    }.disabled(tracks.isEmpty).padding(.top, 6)
                }
                Spacer()
            }
            .padding(24)
            if tracks.isEmpty {
                emptyState(icon: "music.note", text: L("Empty. Right-click a song, or press its heart, to add it."))
            } else {
                songList(tracks, ref: ref)
            }
        }
    }

    private func songList(_ tracks: [Track], ref: ListRef?) -> some View {
        List {
            ForEach(Array(tracks.enumerated()), id: \.element.uid) { i, t in
                SongRow(track: t, number: i + 1, playing: player.current?.id == t.id,
                        isPlaying: player.isPlaying, accent: theme.color,
                        favorite: library.isFavorite(t),
                        time: DurationStore.format(durations.seconds(t)),
                        openArtist: { openArtist(t) },
                        play: { player.play(tracks, at: i) },
                        toggleFavorite: { if !library.toggleFavorite(t) { show(L("Already in Favorites")) } },
                        menu: { trackMenu(t, in: ref) })
                    .contextMenu { trackMenu(t, in: ref) }
                    .modifier(DragIfFixed(track: t, enabled: ref == nil || ref == .recent || ref == .forgotten))
            }
            .onMove(perform: ref.map { r in { library.move(from: $0, to: $1, in: r) } })
            .onDelete(perform: ref.map { r in { library.remove(at: $0, from: r) } })
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
        .scrollContentBackground(.hidden)
        .task(id: tracks.map(\.id)) { await durations.fill(tracks, key: keys.apiKey) }
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(.tertiary)
            Text(text).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, minHeight: 240)
    }

    // MARK: Inspector (Up Next / Lyrics)

    private var inspector: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Picker("", selection: $inspectorTab) {
                    Text(L("Queue (%lld)", player.queue.count)).tag(0)
                    Text(L("Lyrics")).tag(1)
                }.pickerStyle(.segmented).labelsHidden()
                Button { showInspector = false } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help(L("Close panel")).accessibilityLabel(L("Close lyrics and queue panel"))
                    .keyboardShortcut(.escape, modifiers: [])
            }.padding([.horizontal, .top], 12)
            if inspectorTab == 1 {
                LyricsView(player: player, clock: player.clock, track: player.current).padding(.horizontal, 8)
            } else {
                HStack {
                    Toggle(L("Autoplay similar songs"), isOn: $player.autoplay)
                        .toggleStyle(.switch).controlSize(.mini).font(.caption)
                    Spacer()
                    if !player.queue.isEmpty {
                        Button { nameText = ""; prompt = .saveQueue } label: { Image(systemName: "square.and.arrow.down") }
                            .help(L("Save queue as list…")).controlSize(.small).accessibilityLabel(L("Save queue as list"))
                    }
                }.padding(.horizontal, 12)
                List {
                    ForEach(Array(player.queue.enumerated()), id: \.element.uid) { i, t in
                        HStack(spacing: 8) {
                            Artwork(url: t.thumbnail, size: 36, radius: 4)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.title).font(.system(size: 12, weight: i == player.index ? .bold : .regular)).lineLimit(1)
                                Text(t.channel).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Text(DurationStore.format(durations.seconds(t))).font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
                            if i == player.index { Image(systemName: "waveform").foregroundStyle(theme.color) }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { player.playQueue(at: i) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(i + 1). \(t.title), \(t.channel)\(i == player.index ? ", " + L("now playing") : "")")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(.default) { player.playQueue(at: i) }
                    }
                    .onMove { player.moveQueue(from: $0, to: $1) }
                    .onDelete { player.removeFromQueue($0) }
                }
                .listStyle(.plain)
            }
        }
    }

    // MARK: Menus, prompts, actions

    private var suggestions: [String] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return Array(library.searches.filter {
            q.isEmpty || ($0.localizedCaseInsensitiveContains(q) && $0.caseInsensitiveCompare(q) != .orderedSame)
        }.prefix(6))
    }

    private func show(_ text: String) {
        toast = text
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        Task { try? await Task.sleep(for: .seconds(2)); if toast == text { toast = nil } }
    }

    private func commitPrompt() {
        let name = nameText; nameText = ""
        switch prompt {
        case .newList(let t):
            library.createList(name, with: t.map { [$0] } ?? [])
            show(L(t == nil ? "List created" : "Added to new list"))
        case .saveQueue:
            library.createList(name, with: player.queue); show(L("Queue saved as list"))
        case .rename(let id): library.rename(id, to: name)
        case nil: break
        }
        prompt = nil
    }

    @ViewBuilder private func trackMenu(_ t: Track, in ref: ListRef?) -> some View {
        Button(L("Add to queue")) { player.enqueue(t); show(L("Added to queue")) }
        Button(L("Go to artist")) { openArtist(t) }
        Button(library.isFavorite(t) ? L("Remove from favorites") : L("Add to favorites")) {
            if !library.toggleFavorite(t) { show(L("Already in Favorites")); return }
            show(L(library.isFavorite(t) ? "Added to Favorites" : "Removed from Favorites"))
        }
        if let ref, ref != .forgotten, let i = library.tracks(of: ref).firstIndex(where: { $0.id == t.id }) {
            Button(L("Remove from this list"), role: .destructive) {
                library.remove(at: IndexSet(integer: i), from: ref); show(L("Removed"))
            }
        }
        Menu(L("Add to list")) {
            ForEach(library.playlists) { pl in
                Button(pl.name) {
                    show(L(library.add(t, to: pl.id) ? "Added to “%@”" : "Already in “%@”", pl.name))
                }
            }
            if !library.playlists.isEmpty { Divider() }
            Button(L("New list…")) { nameText = ""; prompt = .newList(t) }
        }
    }

    private var keySetup: some View {
        VStack(spacing: 10) {
            Text(L("Paste your YouTube API key")).font(.headline)
            SecureField("AIzaSy…", text: $keyDraft).textFieldStyle(.roundedBorder).frame(width: 300)
            Button(L("Save key")) { keys.save(keyDraft); keyDraft = "" }.disabled(keyDraft.isEmpty)
            Text(L("Stored in your macOS Keychain only.")).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        page = .search
        searching = true; error = nil; hiddenCount = 0
        if YouTubeAPI.parseLink(q) == nil { library.recordSearch(q) }
        Task {
            do {
                if let link = YouTubeAPI.parseLink(q) {
                    switch link {
                    case .playlist(let id): await openPlaylist(id)
                    case .video(let id):
                        let r = try await YouTubeAPI.video(id, key: keys.apiKey)
                        results = r.tracks; hiddenCount = r.hidden
                        if r.tracks.isEmpty { error = L("That video can't be played here.") }
                    }
                } else {
                    let r = try await YouTubeAPI.search(q, key: keys.apiKey)
                    results = r.tracks; hiddenCount = r.hidden; durations.learn(r.tracks)
                }
            } catch { self.error = error.localizedDescription }
            searching = false
        }
    }

    /// A pasted YouTube playlist link: loads every playable track (up to 200) and plays it.
    private func openPlaylist(_ id: String) async {
        searching = true; defer { searching = false }
        do {
            let r = try await YouTubeAPI.playlistTracks(id, key: keys.apiKey)
            guard !r.tracks.isEmpty else { error = L("No playable songs in that playlist."); return }
            player.play(r.tracks, at: 0); showInspector = true; inspectorTab = 0
            show(r.hidden > 0 ? L("Playing %lld songs (%lld hidden)", r.tracks.count, r.hidden) : L("Playing %lld songs", r.tracks.count))
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: Building blocks

struct Artwork: View {
    let url: URL?
    let size: CGFloat
    var radius: CGFloat = 6
    var body: some View {
        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: {
            ZStack { Color.gray.opacity(0.15); Image(systemName: "music.note").foregroundStyle(.secondary) }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(size > 100 ? 0.15 : 0), radius: 6, y: 3)
        .accessibilityHidden(true)
    }
}

/// Playlist cover: 2×2 grid of the first four thumbnails (or one big picture).
struct Mosaic: View {
    let tracks: [Track]
    let size: CGFloat
    var body: some View {
        Group {
            if tracks.count >= 4 {
                let h = size / 2
                VStack(spacing: 0) {
                    HStack(spacing: 0) { Artwork(url: tracks[0].thumbnail, size: h, radius: 0); Artwork(url: tracks[1].thumbnail, size: h, radius: 0) }
                    HStack(spacing: 0) { Artwork(url: tracks[2].thumbnail, size: h, radius: 0); Artwork(url: tracks[3].thumbnail, size: h, radius: 0) }
                }
            } else {
                Artwork(url: tracks.first?.thumbnail, size: size, radius: 0)
            }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
        .accessibilityHidden(true)
    }
}

struct SongRow<Menu_: View>: View {
    let track: Track
    let number: Int
    let playing: Bool
    let isPlaying: Bool
    let accent: Color
    let favorite: Bool
    let time: String
    let openArtist: () -> Void
    let play: () -> Void
    let toggleFavorite: () -> Void
    @ViewBuilder let menu: () -> Menu_
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if hover {
                    Image(systemName: "play.fill").foregroundStyle(.primary)
                } else if playing {
                    Image(systemName: isPlaying ? "waveform" : "speaker.fill").foregroundStyle(accent)
                } else {
                    Text("\(number)").foregroundStyle(.secondary).monospacedDigit()
                }
            }.frame(width: 24).font(.system(size: 12))
            Artwork(url: track.thumbnail, size: 40, radius: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title).font(.system(size: 13, weight: playing ? .semibold : .regular)).foregroundStyle(playing ? accent : .primary).lineLimit(1)
                ArtistLink(name: track.channel, size: 12, action: openArtist)
            }
            Spacer()
            Text(time).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                .accessibilityLabel(time.isEmpty ? "" : L("Length") + " " + time)
            Button(action: toggleFavorite) {
                Image(systemName: favorite ? "heart.fill" : "heart").foregroundStyle(favorite ? Color.red : Color.secondary)
            }.buttonStyle(.plain).opacity(hover || favorite ? 1 : 0)
                .accessibilityLabel(favorite ? L("Remove from favorites") : L("Add to favorites"))
            Menu { menu() } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().opacity(hover ? 1 : 0)
                .accessibilityLabel(L("More actions for %@", track.title))
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2, perform: play)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(number). \(track.title), \(track.channel)\(playing ? ", " + (isPlaying ? L("now playing") : L("current song, paused")) : "")")
        .accessibilityAction(.default, play)
        .accessibilityAction(named: L("Play"), play)
        .accessibilityAction(named: favorite ? L("Remove from favorites") : L("Add to favorites"), toggleFavorite)
    }
}

/// The LCD-like pill in the middle of the toolbar: artwork, title, artist and a seek bar.
struct NowPlayingPill: View {
    @ObservedObject var player: PlayerController
    @ObservedObject var clock: PlaybackClock
    var openArtist: () -> Void = {}

    var body: some View {
        HStack(spacing: 10) {
            Artwork(url: player.current?.thumbnail, size: 34, radius: 4)
            VStack(spacing: 2) {
                if let t = player.current {
                    Text(t.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    ArtistLink(name: t.channel, size: 11, action: openArtist)
                } else {
                    Image(systemName: "apple.logo").hidden().frame(height: 0)
                    Text(L("Nothing playing")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    Text(fmt(clock.position)).monospacedDigit()
                    Slider(value: Binding(get: { clock.position }, set: { clock.position = $0 }),
                           in: 0...max(clock.duration, 1),
                           onEditingChanged: { editing in
                               player.isSeeking = editing
                               if !editing { player.seek(to: clock.position) }
                           }).controlSize(.mini)
                        .accessibilityLabel(L("Song position"))
                        .accessibilityValue(L("%@ of %@", fmt(clock.position), fmt(clock.duration)))
                    Text("-" + fmt(max(clock.duration - clock.position, 0))).monospacedDigit()
                }.font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(player.current.map { L("Now playing: %@, %@", $0.title, $0.channel) } ?? L("Nothing playing"))
    }

    private func fmt(_ s: Double) -> String { let n = Int(max(s, 0)); return String(format: "%d:%02d", n / 60, n % 60) }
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
    @EnvironmentObject var lang: LanguageStore
    var body: some View {
        if let end = player.sleepEndsAt {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let left = max(Int(end.timeIntervalSince(ctx.date)), 0)
                Label(String(format: "%d:%02d", left / 60, left % 60), systemImage: "moon.zzz.fill")
            }
        } else if player.sleepAfterSongArmed {
            Label(L("End of song"), systemImage: "moon.zzz.fill")
        } else {
            Label(L("Sleep"), systemImage: "moon.zzz")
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


/// Which window layout is shown: the classic small player or the Studio window.
enum UIStyle: String {
    case classic, studio
    static let key = "uiStyle"
    static func set(_ s: UIStyle) { UserDefaults.standard.set(s.rawValue, forKey: key) }
}

struct ContentView: View {
    @AppStorage(UIStyle.key) private var style: UIStyle = .studio

    var body: some View {
        Group {
            switch style {
            case .classic: ClassicView()
            case .studio: StudioView()
            }
        }
        .onAppear {   // the layout was called "apple" before it was renamed Studio
            if UserDefaults.standard.string(forKey: UIStyle.key) == "apple" { UIStyle.set(.studio) }
        }
        .onChange(of: style) { _, s in
            // Make the window follow the layout: fixed small card, or a resizable full window.
            DispatchQueue.main.async {
                guard let w = NSApp.windows.first(where: { $0.canBecomeMain }) else { return }
                if s == .studio {
                    w.styleMask.insert(.resizable)
                    w.setContentSize(NSSize(width: 1100, height: 720))
                } else {
                    w.styleMask.remove(.resizable)
                }
            }
        }
    }
}


/// Lets a song be dragged onto a sidebar list. Only where the rows are not reordered by dragging.
struct DragIfFixed: ViewModifier {
    let track: Track
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.draggable(TrackPayload(track: track)) } else { content }
    }
}


/// An artist name that looks clickable: underlined and in the accent colour under the pointer.
struct ArtistLink: View {
    let name: String
    let size: CGFloat
    let action: () -> Void
    @EnvironmentObject var theme: ThemeStore
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Text(name).font(.system(size: size)).underline(hover).lineLimit(1)
                .foregroundStyle(hover ? theme.color : Color.secondary)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(L("Go to artist"))
        .accessibilityLabel(L("Go to artist %@", name))
    }
}
