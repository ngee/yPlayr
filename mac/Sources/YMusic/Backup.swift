import AppKit
import UniformTypeIdentifiers

/// Export / import of favorites, lists, history to a JSON file.
@MainActor
enum Backup {
    static func export(_ library: LibraryStore) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "yPlayr-Library-\(f.string(from: Date())).json"
        panel.message = L("Save a backup of your favorites, lists and history")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try library.exportData().write(to: url, options: .atomic)
            alert(L("Backup saved"), L("%lld favorites and %lld lists saved to “%@”.", library.favorites.count, library.playlists.count, url.lastPathComponent))
        } catch { alert(L("Backup failed"), error.localizedDescription) }
    }

    static func importFile(_ library: LibraryStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = L("Choose a yPlayr backup file. It is added to what you already have; nothing is deleted.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let summary = try library.importData(Data(contentsOf: url))
            alert(L("Backup imported"), summary)
        } catch { alert(L("Import failed"), L("That doesn't look like a yPlayr backup.\n%@", error.localizedDescription)) }
    }

    private static func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title; a.informativeText = text
        a.runModal()
    }
}
