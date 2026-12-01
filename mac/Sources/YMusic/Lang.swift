import SwiftUI

/// In-app language (English, French, German, Italian, Albanian, Turkish).
/// Texts live in Resources/<code>.lproj/Localizable.strings, generated from ../i18n/strings.js.
enum Lang {
    static let all: [(code: String, name: String)] = [
        ("en", "English"), ("fr", "Français"), ("de", "Deutsch"), ("it", "Italiano"), ("es", "Español"), ("pt", "Português"), ("sq", "Shqip"), ("tr", "Türkçe")]

    /// True until the user has picked a language (the app then asks once, on first start).
    static var needsChoice: Bool { UserDefaults.standard.string(forKey: "language") == nil }

    /// Saved choice, else English.
    static func initial() -> String {
        if let s = UserDefaults.standard.string(forKey: "language"), all.contains(where: { $0.code == s }) { return s }
        return "en"
    }

    nonisolated(unsafe) static var code: String = initial()

    static var bundle: Bundle {
        Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }
}

/// Looks a text up in the chosen language. The English text is the key; `%@` / `%lld` take the arguments in order.
func L(_ key: String, _ args: CVarArg...) -> String {
    let f = Lang.bundle.localizedString(forKey: key, value: key, table: nil)
    return args.isEmpty ? f : String(format: f, arguments: args)
}

/// Views that show texts observe this, so they redraw when the language changes.
@MainActor
final class LanguageStore: ObservableObject {
    @Published var code: String { didSet { Lang.code = code; UserDefaults.standard.set(code, forKey: "language") } }
    init() { code = Lang.code }
}

/// A small language chooser (used in the footer and in Settings).
struct LanguageMenu: View {
    @EnvironmentObject var lang: LanguageStore
    var body: some View {
        Menu {
            ForEach(Lang.all, id: \.code) { l in
                Button { lang.code = l.code } label: {
                    if lang.code == l.code { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
                }
            }
        } label: { Label(L("Language"), systemImage: "globe") }
    }
}

/// Shown once, the first time the app starts: English is highlighted by default.
struct LanguagePickerView: View {
    @EnvironmentObject var lang: LanguageStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "globe").font(.largeTitle)
            Text("Choose your language").font(.headline)
            VStack(spacing: 6) {
                ForEach(Lang.all, id: \.code) { l in
                    Button { lang.code = l.code; dismiss() } label: {
                        Text(l.name).frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.bordered)
                    .tint(l.code == "en" ? nil : .gray)
                    .keyboardShortcut(l.code == "en" ? .defaultAction : nil)
                }
            }
            Text("You can change this later with the globe button.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(24).frame(width: 300)
        .interactiveDismissDisabled(false)
        .onDisappear { if Lang.needsChoice { lang.code = "en" } }   // closed without choosing: English
    }
}
