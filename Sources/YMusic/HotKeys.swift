import AppKit
import Carbon.HIToolbox

/// System-wide keyboard shortcuts (work while another app is in front; no special permission needed).
/// Control + Option + Command + P / ← / → / ↑ / ↓
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    private var actions: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var installed = false

    func setup(player: PlayerController) {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKeys.shared.actions[id.id]?() } }
            return noErr
        }, 1, &spec, nil, nil)

        let mods = UInt32(controlKey | optionKey | cmdKey)
        register(UInt32(kVK_ANSI_P), mods, 1) { player.togglePlay() }
        register(UInt32(kVK_RightArrow), mods, 2) { player.next() }
        register(UInt32(kVK_LeftArrow), mods, 3) { player.previous() }
        register(UInt32(kVK_UpArrow), mods, 4) { player.volume = min(100, player.volume + 10) }
        register(UInt32(kVK_DownArrow), mods, 5) { player.volume = max(0, player.volume - 10) }
    }

    private func register(_ key: UInt32, _ mods: UInt32, _ id: UInt32, _ action: @escaping () -> Void) {
        actions[id] = action
        var ref: EventHotKeyRef?
        let hk = EventHotKeyID(signature: OSType(0x594D5543), id: id)
        if RegisterEventHotKey(key, mods, hk, GetApplicationEventTarget(), 0, &ref) == noErr, let ref { refs.append(ref) }
    }
}
