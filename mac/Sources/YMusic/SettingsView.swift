import SwiftUI

/// Settings window: one tab per topic, native grouped forms, works in light and dark.
struct SettingsView: View {
    @AppStorage(UpdateStore.autoKey) private var autoUpdate = true
    @EnvironmentObject var keys: KeyStore
    @EnvironmentObject var lang: LanguageStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeStore
    @State private var text = ""

    var body: some View {
        TabView {
            general.tabItem { Label(L("General"), systemImage: "gearshape") }
            apiKey.tabItem { Label(L("API Key"), systemImage: "key") }
            backup.tabItem { Label(L("Backup"), systemImage: "externaldrive") }
            shortcuts.tabItem { Label(L("Global shortcuts"), systemImage: "command") }
        }
        .frame(width: 520, height: 440)
    }

    private var general: some View {
        Form {
            Section(L("Mode")) {
                ModePicker()
            }
            Section(L("Colour")) {
                AppearanceView(showMode: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section(L("Language")) {
                LanguageMenu().menuStyle(.button).fixedSize()
            }
            Section(L("Updates")) {
                Toggle(L("Check for updates automatically"), isOn: $autoUpdate)
                Text(L("Once a month, yPlayr asks GitHub whether a newer version exists. GitHub can see your IP address; nothing else is sent. On by default."))
                    .font(.caption).foregroundStyle(.secondary)
                Button(L("Check for Updates…")) { UpdatePrompt.run() }
            }
        }
        .formStyle(.grouped)
    }

    private var apiKey: some View {
        Form {
            Section(L("YouTube Data API key")) {
                SecureField("AIzaSy…", text: $text)
                HStack {
                    Button(L("Save")) { keys.save(text); text = "" }.disabled(text.isEmpty)
                        .keyboardShortcut(.defaultAction)
                    Button(L("Remove key"), role: .destructive) { keys.save("") }.disabled(keys.apiKey.isEmpty)
                    Spacer()
                    Label(keys.saveError ?? (keys.apiKey.isEmpty ? L("No key stored") : L("Key stored in Keychain")),
                          systemImage: keys.saveError != nil ? "exclamationmark.triangle.fill" : (keys.apiKey.isEmpty ? "circle" : "checkmark.circle.fill"))
                        .font(.caption)
                        .foregroundStyle(keys.saveError != nil ? Color.red : (keys.apiKey.isEmpty ? Color.secondary : Color.green))
                }
            }
        }
        .formStyle(.grouped)
    }

    private var backup: some View {
        Form {
            Section(L("Backup")) {
                Text(L("Save your favorites, lists and history to a file, or restore them from one."))
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button(L("Export…")) { Backup.export(library) }
                    Button(L("Import…")) { Backup.importFile(library) }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var shortcuts: some View {
        Form {
            Section(L("Global shortcuts")) {
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                    row("⌃⌥⌘P", L("Play / Pause"))
                    row("⌃⌥⌘→", L("Next Song"))
                    row("⌃⌥⌘←", L("Previous Song"))
                    row("⌃⌥⌘↑", L("Volume Up"))
                    row("⌃⌥⌘↓", L("Volume Down"))
                }
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ keys: String, _ what: String) -> some View {
        GridRow {
            Text(keys).font(.system(.body, design: .monospaced))
            Text(what).foregroundStyle(.secondary)
        }
    }
}
