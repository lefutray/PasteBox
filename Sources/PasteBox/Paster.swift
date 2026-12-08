import AppKit
import ApplicationServices
import Carbon.HIToolbox
import PasteBoxCore

enum Paster {
    /// Writes every pasteboard item of the clip and returns the resulting change count.
    static func write(_ item: ClipItem, to pasteboard: NSPasteboard) -> Int {
        pasteboard.clearContents()
        pasteboard.writeObjects(item.items.map { types -> NSPasteboardItem in
            let pasteboardItem = NSPasteboardItem()
            for (type, data) in types { pasteboardItem.setData(data, forType: NSPasteboard.PasteboardType(type)) }
            return pasteboardItem
        })
        return pasteboard.changeCount
    }

    static func writeText(_ text: String) -> Int {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard.changeCount
    }

    /// Posts ⌘V to the frontmost app; needs Accessibility trust.
    static func pasteCommandV() {
        // shortcut: kVK_ANSI_V is the QWERTY key position, translate with UCKeyTranslate when non-QWERTY users report wrong pastes
        let source = CGEventSource(stateID: .combinedSessionState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }

    @discardableResult
    static func ensureAccessibility(prompt: Bool) -> Bool {
        // Literal value of kAXTrustedCheckOptionPrompt; avoids depending on how each SDK imports that constant.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }
}
