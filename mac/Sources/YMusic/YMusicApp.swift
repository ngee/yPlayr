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
                .preferredColorScheme(theme.scheme)
                .onAppear { wire() }
        }
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(L("Check for Updates…")) { UpdatePrompt.run() }
            }
            CommandMenu(L("Settings")) {
                SettingsLink { Text(L("Settings…")) }
                Divider()
                Menu(L("Language")) {
                    ForEach(Lang.all, id: \.code) { l in
                        Button { lang.code = l.code } label: {
                            if lang.code == l.code { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
                        }
                    }
                }
                Menu(L("Colour")) {
                    ForEach(Array(ThemeStore.shades.enumerated()), id: \.offset) { i, shade in
                        Button { theme.index = i } label: {
                            if theme.index == i { Label(shade.name, systemImage: "checkmark") } else { Text(shade.name) }
                        }
                    }
                }
                Divider()
                Button(L("Export Library…")) { Backup.export(library) }
                Button(L("Import Library…")) { Backup.importFile(library) }
            }
            CommandMenu(L("View Style")) {
                Button(L("Small Player (Classic)")) { UIStyle.set(.classic) }.keyboardShortcut("1", modifiers: [.command, .option])
                Button(L("Studio")) { UIStyle.set(.studio) }.keyboardShortcut("2", modifiers: [.command, .option])
            }
            CommandMenu(L("Playback")) {
                Button(L("Play / Pause")) { player.togglePlay() }.keyboardShortcut(.space, modifiers: [])
                Button(L("Next Song")) { player.next() }.keyboardShortcut(.rightArrow, modifiers: .command)
                Button(L("Previous Song")) { player.previous() }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button(L("Volume Up")) { player.volume = min(player.volume + 10, 100) }.keyboardShortcut(.upArrow, modifiers: .command)
                Button(L("Volume Down")) { player.volume = max(player.volume - 10, 0) }.keyboardShortcut(.downArrow, modifiers: .command)
                Button(L("Shuffle")) { player.shuffle.toggle() }.keyboardShortcut("s", modifiers: [.command, .option])
                Button(L("Repeat")) { player.cycleRepeat() }.keyboardShortcut("r", modifiers: [.command, .option])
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
                .preferredColorScheme(theme.scheme)
        } label: {
            Image(systemName: player.isPlaying ? "waveform" : "music.note")
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView().environmentObject(keys).environmentObject(library).environmentObject(theme).environmentObject(lang).tint(theme.color).preferredColorScheme(theme.scheme)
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
