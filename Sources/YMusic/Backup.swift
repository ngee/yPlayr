import AppKit
import UniformTypeIdentifiers

/// Export / import of favorites, lists, history to a JSON file.
@MainActor
enum Backup {
    static func export(_ library: LibraryStore) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "YMusic-Library-\(f.string(from: Date())).json"
        panel.message = "Save a backup of your favorites, lists and history"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try library.exportData().write(to: url, options: .atomic)
            alert("Backup saved", "\(library.favorites.count) favorites and \(library.playlists.count) lists saved to “\(url.lastPathComponent)”.")
        } catch { alert("Backup failed", error.localizedDescription) }
    }

    static func importFile(_ library: LibraryStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a YMusic backup file. It is added to what you already have; nothing is deleted."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let summary = try library.importData(Data(contentsOf: url))
            alert("Backup imported", summary)
        } catch { alert("Import failed", "That doesn't look like a YMusic backup.\n\(error.localizedDescription)") }
    }

    private static func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title; a.informativeText = text
        a.runModal()
    }
}
