import AppKit
import Carbon.HIToolbox

// MARK: - Global hotkey (Carbon: works without Accessibility permission)

@MainActor
final class HotKey {
    private static var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    /// The shortcut currently registered, or nil when none could be.
    private(set) var registered: Shortcut?

    var isRegistered: Bool { registered != nil }

    var menuModifiers: NSEvent.ModifierFlags {
        guard let modifiers = registered?.modifiers else { return [] }
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.control) { flags.insert(.control) }
        return flags
    }

    /// A menu can only show single-character keys.
    var menuKeyEquivalent: String {
        guard let key = registered?.key, key.count == 1 else { return "" }
        return key.lowercased()
    }

    var displayShortcut: String? { registered?.display }

    init(action: @escaping () -> Void) {
        HotKey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            guard let event,
                  GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID) == noErr,
                  hotKeyID.signature == OSType(0x5053_544C), hotKeyID.id == 1 else {
                return OSStatus(eventNotHandledErr)
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKey.action?() } }
            return noErr
        }, 1, &spec, nil, &handlerRef)
        if handlerStatus != noErr {
            NSLog("Pasteds: hotkey handler installation failed (status %d)", handlerStatus)
        }
    }

    /// Registers `shortcut`, or `fallback` when another app owns it. Returns false,
    /// with nothing registered, when neither is available.
    @discardableResult
    func register(_ shortcut: Shortcut, fallback: Shortcut? = nil) -> Bool {
        unregister()
        guard handlerRef != nil else { return false }
        let id = EventHotKeyID(signature: OSType(0x5053_544C), id: 1) // 'PSTL'
        for candidate in [shortcut, fallback].compactMap({ $0 }) {
            // Exclusivity makes collisions detectable. A shared registration could silently
            // receive no events while another app owns this shortcut exclusively.
            let status = RegisterEventHotKey(UInt32(candidate.keyCode), UInt32(Self.carbonModifiers(candidate.modifiers)), id,
                                             GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
            if status == noErr {
                registered = candidate
                return true
            }
            NSLog("Pasteds: hotkey registration failed (%@, status %d)", candidate.display, status)
        }
        return false
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        registered = nil
    }

    private static func carbonModifiers(_ modifiers: Shortcut.Modifiers) -> Int {
        var carbon = 0
        if modifiers.contains(.command) { carbon |= cmdKey }
        if modifiers.contains(.shift) { carbon |= shiftKey }
        if modifiers.contains(.option) { carbon |= optionKey }
        if modifiers.contains(.control) { carbon |= controlKey }
        return carbon
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}
