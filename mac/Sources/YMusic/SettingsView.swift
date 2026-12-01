import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var keys: KeyStore
    @EnvironmentObject var library: LibraryStore
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YouTube Data API key").font(.headline)
            SecureField("AIzaSy…", text: $text).textFieldStyle(.roundedBorder)
            HStack {
                Button("Save") { keys.save(text); text = "" }.disabled(text.isEmpty)
                Button("Remove key", role: .destructive) { keys.save("") }
                Spacer()
                Text(keys.apiKey.isEmpty ? "No key stored" : "Key stored in Keychain")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
        .safeAreaInset(edge: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Backup").font(.headline)
                Text("Save your favorites, lists and history to a file, or restore them from one.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Export…") { Backup.export(library) }
                    Button("Import…") { Backup.importFile(library) }
                }
                Divider()
                Text("Global shortcuts").font(.headline)
                Text("⌃⌥⌘P  play / pause     ⌃⌥⌘→  next     ⌃⌥⌘←  previous\n⌃⌥⌘↑  volume up     ⌃⌥⌘↓  volume down")
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
            }
            .padding(.horizontal, 20).padding(.top, 16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .bottom) { EmptyView() }
        .safeAreaInset(edge: .bottom) {
            Divider()
            AppearanceView().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
