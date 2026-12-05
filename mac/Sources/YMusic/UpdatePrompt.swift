import AppKit

/// "Check for Updates…": asks GitHub, then tells you in a small window. Download opens the release page in your browser.
@MainActor
enum UpdatePrompt {
    private static var running = false

    static func run() {
        guard !running else { return }
        running = true
        Task {
            defer { running = false }
            switch await UpdateCheck.check() {
            case .upToDate(let v):
                show(title: L("You're up to date"), text: L("yPlayr %@ is the newest version.", v), release: nil)
            case .available(let r):
                show(title: L("yPlayr %@ is available", r.version),
                     text: L("You have version %@.", UpdateCheck.currentVersion) + (r.notes.isEmpty ? "" : "\n\n" + String(r.notes.prefix(700))),
                     release: r)
            case .failed:
                show(title: L("Couldn't check for updates"), text: L("Check your internet connection and try again."), release: nil)
            }
        }
    }

    private static func show(title: String, text: String, release: UpdateCheck.Release?) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        if release != nil {
            a.addButton(withTitle: L("Download"))
            a.addButton(withTitle: L("Not now"))
        } else {
            a.addButton(withTitle: L("OK"))
        }
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn, let r = release, UpdateCheck.isTrusted(r.url) {
            NSWorkspace.shared.open(r.url)                      // only ever a release page on github.com/ngee/yPlayr
        }
    }
}

/// The quiet automatic check (Settings → General → Updates, on by default, can be switched off). At most once a month, Studio window only.
@MainActor
final class UpdateStore: ObservableObject {
    static let autoKey = "autoUpdateCheck"
    private static let lastKey = "lastUpdateCheck"
    private static let dismissedKey = "dismissedUpdate"

    @Published private(set) var notice: UpdateCheck.Release?

    func checkIfDue() async {
        let d = UserDefaults.standard
        guard (d.object(forKey: Self.autoKey) as? Bool) ?? true else { return }   // on unless you switched it off
        let last = d.double(forKey: Self.lastKey)
        guard Date().timeIntervalSince1970 - last > 30 * 24 * 3600 else { return }
        let outcome = await UpdateCheck.check()
        if case .failed = outcome { return }                              // offline: try again next time Studio opens
        d.set(Date().timeIntervalSince1970, forKey: Self.lastKey)         // answered: ask again next month
        guard case .available(let r) = outcome else { return }
        if d.string(forKey: Self.dismissedKey) != r.version { notice = r }
    }

    func dismiss() {
        if let r = notice { UserDefaults.standard.set(r.version, forKey: Self.dismissedKey) }
        notice = nil
    }

    func download() {
        if let r = notice, UpdateCheck.isTrusted(r.url) { NSWorkspace.shared.open(r.url) }
        dismiss()
    }
}
