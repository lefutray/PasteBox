import AppKit
import PasteBoxCore

enum MenuBuilder {
    static func addClips(_ clips: [ClipItem], to menu: NSMenu, action: Selector, target: AnyObject) {
        if clips.isEmpty { menu.addItem(placeholder("No clips yet")) }
        for (index, clip) in clips.enumerated() {
            // Bare digits, so typing 1…9 or 0 in the open popup picks one of the first ten clips.
            let key = index < 10 ? String((index + 1) % 10) : ""
            let item = NSMenuItem(title: clip.title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = []
            item.target = target
            item.representedObject = clip.id
            item.image = image(for: clip)
            item.toolTip = clip.text.map { String($0.prefix(500)) }
            menu.addItem(item)
        }
    }

    static func snippetsMenu(_ library: SnippetLibrary, action: Selector, target: AnyObject) -> NSMenu {
        let menu = NSMenu(title: "Snippets")
        if library.folders.isEmpty { menu.addItem(placeholder("No snippets")) }
        for folder in library.folders {
            let submenu = NSMenu(title: folder.name)
            if folder.snippets.isEmpty { submenu.addItem(placeholder("No snippets")) }
            for snippet in folder.snippets {
                let item = NSMenuItem(title: snippet.title, action: action, keyEquivalent: "")
                item.target = target
                item.representedObject = snippet.clip
                item.image = image(for: snippet.clip)
                submenu.addItem(item)
            }
            menu.addItem(withTitle: folder.name, action: nil, keyEquivalent: "").submenu = submenu
        }
        return menu
    }

    private static func placeholder(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private static func image(for clip: ClipItem) -> NSImage? {
        if let color = clip.hexColor {
            return NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
                let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
                NSColor(srgbRed: color.r, green: color.g, blue: color.b, alpha: 1).setFill()
                path.fill()
                NSColor.tertiaryLabelColor.setStroke()  // keeps white swatches visible on a light menu
                path.stroke()
                return true
            }
        }
        let first = clip.items.first ?? [:]
        if let data = first[PasteboardTypes.png] ?? first[PasteboardTypes.tiff],
           let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 {
            // Width cap keeps a panorama screenshot from making the whole menu screen-wide.
            let scale = min(1, 48 / image.size.height, 240 / image.size.width)
            image.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
            return image
        }
        if let data = first[PasteboardTypes.fileURL], let url = URL(dataRepresentation: data, relativeTo: nil) {
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 16, height: 16)
            return icon
        }
        return nil
    }
}
