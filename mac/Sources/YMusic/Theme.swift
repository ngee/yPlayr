import SwiftUI

struct PinkShade: Identifiable {
    let name: String
    let hex: UInt32
    var id: String { name }
    var color: Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// The chosen accent colour (saved in UserDefaults).
@MainActor
final class ThemeStore: ObservableObject {
    static let shades: [PinkShade] = [
        .init(name: "Blush",         hex: 0xF8BBD0),
        .init(name: "Cotton Candy",  hex: 0xFFA6C9),
        .init(name: "Petal",         hex: 0xF48FB1),
        .init(name: "Bubblegum",     hex: 0xFF80AB),
        .init(name: "Flamingo",      hex: 0xF06292),
        .init(name: "Rose",          hex: 0xEC407A),
        .init(name: "Hot Pink",      hex: 0xE91E63),
        .init(name: "Raspberry",     hex: 0xD81B60),
        .init(name: "Magenta Rose",  hex: 0xC2185B),
        .init(name: "Deep Fuchsia",  hex: 0xAD1457)
    ]

    /// System / light / dark. New installs start in dark.
    enum Mode: String, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var scheme: ColorScheme? { self == .system ? nil : (self == .light ? .light : .dark) }
    }
    @Published var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "appearanceMode") ?? "dark") ?? .dark {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "appearanceMode") }
    }
    var scheme: ColorScheme? { mode.scheme }

    @Published var index: Int { didSet { UserDefaults.standard.set(index, forKey: "themeIndex") } }

    init() {
        let saved = UserDefaults.standard.object(forKey: "themeIndex") as? Int ?? 5
        index = Self.shades.indices.contains(saved) ? saved : 5
    }

    var shade: PinkShade { Self.shades[index] }
    var color: Color { shade.color }
}

/// Window background: the system background with a soft tint of the accent colour.
struct ThemeBackground: View {
    @EnvironmentObject var theme: ThemeStore

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            theme.color.opacity(0.10)
        }
    }
}

struct AppearanceView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var lang: LanguageStore
    var showMode = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Colour")).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 10), count: 5), spacing: 10) {
                ForEach(0..<ThemeStore.shades.count, id: \.self) { swatch($0) }
            }
            Text(theme.shade.name).font(.caption).foregroundStyle(.secondary)

            if showMode {
                Divider()
                Text(L("Mode")).font(.headline)
                ModePicker()
            }
        }
        .padding(16)
        .frame(width: 220)
    }

    private func swatch(_ i: Int) -> some View {
        let shade = ThemeStore.shades[i]
        return Button { theme.index = i } label: {
            Circle().fill(shade.color)
                .frame(width: 30, height: 30)
                .overlay(Circle().stroke(Color.black.opacity(0.12)))
                .overlay {
                    if theme.index == i {
                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                    }
                }
        }
        .buttonStyle(.plain)
        .help(shade.name)
    }
}

/// System / Light / Dark.
struct ModePicker: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var lang: LanguageStore
    var body: some View {
        Picker(L("Mode"), selection: $theme.mode) {
            Text(L("System")).tag(ThemeStore.Mode.system)
            Text(L("Light")).tag(ThemeStore.Mode.light)
            Text(L("Dark")).tag(ThemeStore.Mode.dark)
        }
        .pickerStyle(.segmented).labelsHidden()
        .accessibilityLabel(L("Mode"))
    }
}
