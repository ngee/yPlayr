import SwiftUI

@main
struct YMusicApp: App {
    @StateObject private var player = PlayerController()
    @StateObject private var keys = KeyStore()
    @StateObject private var library = LibraryStore()
    @StateObject private var theme = ThemeStore()

    var body: some Scene {
        Window("YMusic", id: "main") {
            ContentView()
                .environmentObject(player)
                .environmentObject(keys)
                .environmentObject(library)
                .environmentObject(theme)
                .tint(theme.color)
                .preferredColorScheme(.light)
                .onAppear { wire() }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .importExport) {
                Button("Export Library…") { Backup.export(library) }
                Button("Import Library…") { Backup.importFile(library) }
            }
        }
        MenuBarExtra {
            MiniPlayerView()
                .environmentObject(player)
                .environmentObject(theme)
                .preferredColorScheme(.light)
        } label: {
            Image(systemName: player.isPlaying ? "waveform" : "music.note")
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView().environmentObject(keys).environmentObject(library).environmentObject(theme).tint(theme.color).preferredColorScheme(.light)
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
