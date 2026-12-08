import AppKit
import Carbon.HIToolbox
import SwiftUI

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

// MARK: - Writing clips back and pasting into the frontmost app

@MainActor
enum Paster {
    @discardableResult
    static func write(_ clip: Clip, store: ClipStore) -> Bool {
        write([clip], store: store)
    }

    /// Prepare all representations before touching the destination pasteboard.
    /// A named pasteboard can be supplied for tests without changing the real clipboard.
    @discardableResult
    static func write(_ clips: [Clip], store: ClipStore,
                      pasteboard: NSPasteboard = .general, separator: String = "\n") -> Bool {
        guard !clips.isEmpty else { return false }
        var contents: [PasteContent] = []
        for clip in clips {
            switch clip.kind {
            case .text, .link:
                guard let text = clip.text else { return false }
                contents.append(.text(text))
            case .file:
                guard let paths = clip.paths, !paths.isEmpty,
                      paths.allSatisfy({ FileManager.default.fileExists(atPath: $0) }) else { return false }
                contents.append(.files(paths.map { URL(fileURLWithPath: $0) }))
            case .image:
                guard let url = store.imageURL(for: clip),
                      let data = try? Data(contentsOf: url),
                      let image = NSImage(data: data), image.isValid else { return false }
                contents.append(.image(data, image))
            }
        }

        let objects: [NSPasteboardWriting]
        if contents.allSatisfy(\.isText) {
            let item = NSPasteboardItem()
            guard item.setString(contents.map(\.plainText).joined(separator: separator), forType: .string) else { return false }
            objects = [item]
        } else if contents.allSatisfy(\.isFiles) {
            // File URLs remain separate native pasteboard items so Finder can paste all of them.
            var seen = Set<URL>()
            objects = contents.flatMap(\.fileURLs).filter { seen.insert($0).inserted }.map { $0 as NSURL }
        } else if contents.count == 1, case let .image(data, image) = contents[0] {
            let item = NSPasteboardItem()
            guard item.setData(data, forType: .png), let tiff = image.tiffRepresentation,
                  item.setData(tiff, forType: .tiff) else { return false }
            objects = [item]
        } else {
            // A single rich document keeps images interleaved with text in the selected order.
            // Plain text destinations receive text, file paths, and explicit image placeholders.
            let rich = NSMutableAttributedString(string: "")
            for (index, content) in contents.enumerated() {
                if index > 0 { rich.append(NSAttributedString(string: separator)) }
                switch content {
                case let .text(text):
                    rich.append(NSAttributedString(string: text))
                case let .files(urls):
                    for (fileIndex, url) in urls.enumerated() {
                        if fileIndex > 0 { rich.append(NSAttributedString(string: "\n")) }
                        rich.append(NSAttributedString(string: url.path, attributes: [.link: url]))
                    }
                case let .image(data, _):
                    let attachment = NSTextAttachment(data: data, ofType: "public.png")
                    attachment.fileWrapper?.preferredFilename = "Image-\(index + 1).png"
                    rich.append(NSAttributedString(attachment: attachment))
                }
            }
            guard let rtfd = try? rich.data(from: NSRange(location: 0, length: rich.length),
                                            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd]) else { return false }
            let item = NSPasteboardItem()
            guard item.setData(rtfd, forType: .rtfd),
                  item.setString(contents.map(\.plainText).joined(separator: separator), forType: .string) else { return false }
            objects = [item]
        }
        guard !objects.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(objects)
    }

    private enum PasteContent {
        case text(String)
        case files([URL])
        case image(Data, NSImage)

        var isText: Bool { if case .text = self { return true }; return false }
        var isFiles: Bool { if case .files = self { return true }; return false }
        var fileURLs: [URL] { if case let .files(urls) = self { return urls }; return [] }
        var plainText: String {
            switch self {
            case let .text(text): text
            case let .files(urls): urls.map(\.path).joined(separator: "\n")
            case .image: "[Image]"
            }
        }
    }

    /// Simulates ⌘V. Needs Accessibility permission.
    static func sendPasteKeystroke() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = CGKeyCode(kVK_ANSI_V)
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}

// MARK: - App icons and their tint colors for card headers

@MainActor
final class AppMeta {
    static let shared = AppMeta()
    struct Info { let icon: NSImage?; let color: Color }
    private var cache: [String: Info] = [:]
    private let fallback = Info(icon: nil, color: Color(nsColor: .systemGray))

    func info(for bundleID: String?) -> Info {
        guard let bundleID else { return fallback }
        if let hit = cache[bundleID] { return hit }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            cache[bundleID] = fallback
            return fallback
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        let info = Info(icon: icon, color: Color(nsColor: Self.tint(of: icon)))
        cache[bundleID] = info
        return info
    }

    /// Saturation-weighted average color of an icon, kept in a range white text reads well on.
    private static func tint(of image: NSImage) -> NSColor {
        let side = 24
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: side * 4, bitsPerPixel: 32) else { return .systemGray }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()

        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for x in 0..<side {
            for y in 0..<side {
                guard let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.6 else { continue }
                let weight = 0.15 + c.saturationComponent * 2
                r += c.redComponent * weight
                g += c.greenComponent * weight
                b += c.blueComponent * weight
                total += weight
            }
        }
        guard total > 0 else { return .systemGray }
        let avg = NSColor(deviceRed: r / total, green: g / total, blue: b / total, alpha: 1)
        let hue = avg.hueComponent
        let sat = min(avg.saturationComponent * 1.25, 0.9)
        let bri = min(max(avg.brightnessComponent, 0.42), sat < 0.15 ? 0.45 : 0.78)
        return NSColor(deviceHue: hue, saturation: sat, brightness: bri, alpha: 1)
    }
}
