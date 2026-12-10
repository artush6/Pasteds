import AppKit
import Carbon.HIToolbox

// MARK: - Global hotkey (Carbon: works without Accessibility permission)

@MainActor
final class HotKey {
    private static var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private(set) var registeredModifiers: Int?

    var isRegistered: Bool { registeredModifiers != nil }

    var menuModifiers: NSEvent.ModifierFlags {
        guard let modifiers = registeredModifiers else { return [] }
        var flags: NSEvent.ModifierFlags = []
        if modifiers & cmdKey != 0 { flags.insert(.command) }
        if modifiers & shiftKey != 0 { flags.insert(.shift) }
        if modifiers & optionKey != 0 { flags.insert(.option) }
        if modifiers & controlKey != 0 { flags.insert(.control) }
        return flags
    }

    var displayShortcut: String? {
        guard let modifiers = registeredModifiers else { return nil }
        return (modifiers & controlKey != 0 ? "⌃" : "")
            + (modifiers & optionKey != 0 ? "⌥" : "")
            + (modifiers & shiftKey != 0 ? "⇧" : "")
            + (modifiers & cmdKey != 0 ? "⌘" : "") + "V"
    }

    init(keyCode: Int, modifiers: Int, fallbackModifiers: Int = cmdKey | optionKey,
         action: @escaping () -> Void) {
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
        guard handlerStatus == noErr else {
            NSLog("Pasteds: hotkey handler installation failed (status %d)", handlerStatus)
            return
        }

        let id = EventHotKeyID(signature: OSType(0x5053_544C), id: 1) // 'PSTL'
        let candidates = modifiers == fallbackModifiers ? [modifiers] : [modifiers, fallbackModifiers]
        for candidate in candidates {
            // Exclusivity makes collisions detectable. A shared registration could silently
            // receive no events while another app owns this shortcut exclusively.
            let status = RegisterEventHotKey(UInt32(keyCode), UInt32(candidate), id,
                                             GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
            if status == noErr {
                registeredModifiers = candidate
                return
            }
            NSLog("Pasteds: hotkey registration failed (modifiers %d, status %d)", candidate, status)
        }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        handlerRef = nil
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}
