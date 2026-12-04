import SwiftUI

@main
struct YMusicApp: App {
    @StateObject private var player = PlayerController()
    @StateObject private var keys = KeyStore()
    @StateObject private var library = LibraryStore()
    @StateObject private var theme = ThemeStore()
    @StateObject private var lang = LanguageStore()

    var body: some Scene {
        Window("yPlayr", id: "main") {
            ContentView()
                .environmentObject(player)
                .environmentObject(keys)
                .environmentObject(library)
                .environmentObject(theme)
                .environmentObject(lang)
                .tint(theme.color)
                .preferredColorScheme(.light)
                .onAppear { wire() }
        }
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified)
        .windowResizability(.contentSize)
        .commands {
            CommandMenu("View Style") {
                Button("Small Player (Classic)") { UIStyle.set(.classic) }.keyboardShortcut("1", modifiers: [.command, .option])
                Button("Apple Music Style") { UIStyle.set(.apple) }.keyboardShortcut("2", modifiers: [.command, .option])
            }
            CommandMenu("Playback") {
                Button("Play / Pause") { player.togglePlay() }.keyboardShortcut(.space, modifiers: [])
                Button("Next Song") { player.next() }.keyboardShortcut(.rightArrow, modifiers: .command)
                Button("Previous Song") { player.previous() }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button("Volume Up") { player.volume = min(player.volume + 10, 100) }.keyboardShortcut(.upArrow, modifiers: .command)
                Button("Volume Down") { player.volume = max(player.volume - 10, 0) }.keyboardShortcut(.downArrow, modifiers: .command)
                Button("Shuffle") { player.shuffle.toggle() }.keyboardShortcut("s", modifiers: [.command, .option])
                Button("Repeat: Off / All / One Song") { player.cycleRepeat() }.keyboardShortcut("r", modifiers: [.command, .option])
            }
            CommandGroup(replacing: .importExport) {
                Button(L("Export Library…")) { Backup.export(library) }
                Button(L("Import Library…")) { Backup.importFile(library) }
            }
        }
        MenuBarExtra {
            MiniPlayerView()
                .environmentObject(player)
                .environmentObject(theme)
                .environmentObject(lang)
                .preferredColorScheme(.light)
        } label: {
            Image(systemName: player.isPlaying ? "waveform" : "music.note")
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView().environmentObject(keys).environmentObject(library).environmentObject(theme).environmentObject(lang).tint(theme.color).preferredColorScheme(.light)
        }
    }

    /// One-time wiring between the player, your library and the API key.
    @MainActor private func wire() {
        player.onPlayed = { library.recordPlayed($0) }
        HotKeys.shared.setup(player: player)
        player.autoFill = { last in
            let (artist, title) = LyricsAPI.split(last)
            guard let r = try? await YouTubeAPI.search(artist ?? title, key: keys.apiKey) else { return [] }
            let seen = Set(player.queue.map(\.id)).union(library.recent.prefix(30).map(\.id))
            return Array(r.tracks.filter { !seen.contains($0.id) }.prefix(8))
        }
    }
}
