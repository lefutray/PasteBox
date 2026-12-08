import Carbon.HIToolbox
import Foundation

/// Global shortcuts through Carbon, which (unlike event taps) needs no Accessibility permission.
enum HotKeys {
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false

    static func register(keyCode: Int, modifiers: Int, handler: @escaping () -> Void) {
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hotKeyID = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
                let id = hotKeyID.id
                // Leave the Carbon callback first so handlers can start modal menu tracking.
                DispatchQueue.main.async { HotKeys.handlers[id]?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        let id = UInt32(handlers.count + 1)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: 0x5042_4F58, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr {
            handlers[id] = handler
        } else {
            NSLog("PasteBox: could not register shortcut (key \(keyCode), status \(status)); another app may own it")
        }
    }
}
