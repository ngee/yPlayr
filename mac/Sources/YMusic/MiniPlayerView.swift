import SwiftUI

/// The small player that drops down from the menu-bar icon.
struct MiniPlayerView: View {
    @EnvironmentObject var player: PlayerController
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var lang: LanguageStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MarqueeText(text: player.current?.title ?? "Nothing playing", active: player.isPlaying)
            Text(player.current?.channel ?? "—").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            ProgressSection(player: player, clock: player.clock)
            HStack(spacing: 16) {
                Button { player.previous() } label: { Image(systemName: "backward.fill") }
                Button { player.togglePlay() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3)
                }
                Button { player.stop() } label: { Image(systemName: "stop.fill") }.help(L("Stop"))
                Button { player.next() } label: { Image(systemName: "forward.fill") }
                Spacer()
                Image(systemName: "speaker.fill").font(.caption).foregroundStyle(.secondary)
                Slider(value: $player.volume, in: 0...100).frame(width: 80).controlSize(.mini)
            }
            .buttonStyle(.plain)
            Divider()
            HStack {
                Button(L("Open yPlayr")) {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button(L("Quit")) { NSApp.terminate(nil) }
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 300)
        .tint(theme.color)
    }
}
