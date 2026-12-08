import AppKit
import PasteBoxCore

final class ClipboardMonitor {
    var onCapture: (ClipItem) -> Void = { _ in }
    /// Change count of a write PasteBox made itself, so it is not recorded again.
    var ignoreChangeCount = -1
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var timer: Timer?

    func start() {
        // NSPasteboard posts no change notifications, so poll its change counter.
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        let excluded = UserDefaults.standard.stringArray(forKey: "excludedBundleIDs") ?? []
        guard lastChangeCount != ignoreChangeCount,
              !(pasteboard.types ?? []).contains(where: { PasteboardTypes.concealed.contains($0.rawValue) }),
              !excluded.contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "") else { return }

        let items = (pasteboard.pasteboardItems ?? []).compactMap(Self.capture)
        // shortcut: clips over ~20 MB are skipped to keep the whole-file plist save fast, store blobs in separate files when users need huge images
        let size = items.reduce(0) { total, item in total + item.values.reduce(0) { $0 + $1.count } }
        guard !items.isEmpty, size <= 20_000_000 else { return }

        let title = Self.title(for: items)
        onCapture(ClipItem(title: title.count > 60 ? String(title.prefix(60)) + "…" : title, items: items))
    }

    private static func capture(_ item: NSPasteboardItem) -> [String: Data]? {
        var data: [String: Data] = [:]
        for type in PasteboardTypes.supported where item.types.contains(NSPasteboard.PasteboardType(type)) {
            data[type] = item.data(forType: NSPasteboard.PasteboardType(type))
        }
        if data[PasteboardTypes.png] != nil { data[PasteboardTypes.tiff] = nil }  // TIFF duplicates the PNG at many times the size
        // Finder copies file reference URLs (file:///.file/id=…); keep the path so history survives reboots and shows names.
        if let ref = data[PasteboardTypes.fileURL],
           let url = URL(dataRepresentation: ref, relativeTo: nil).flatMap({ ($0 as NSURL).filePathURL }) {
            data[PasteboardTypes.fileURL] = url.dataRepresentation
        }
        return data.isEmpty ? nil : data
    }

    private static func title(for items: [[String: Data]]) -> String {
        let first = items[0]
        if let text = first[PasteboardTypes.string].flatMap({ String(data: $0, encoding: .utf8) }),
           let line = text.split(whereSeparator: \.isNewline)
               .map({ $0.trimmingCharacters(in: .whitespaces) })
               .first(where: { !$0.isEmpty }) {
            return line
        }
        let names = items.compactMap { item in
            item[PasteboardTypes.fileURL].flatMap { URL(dataRepresentation: $0, relativeTo: nil)?.lastPathComponent }
        }
        if !names.isEmpty { return names.joined(separator: ", ") }
        if let url = first[PasteboardTypes.url].flatMap({ URL(dataRepresentation: $0, relativeTo: nil) }) {
            return url.absoluteString
        }
        if let image = (first[PasteboardTypes.png] ?? first[PasteboardTypes.tiff]).flatMap(NSImage.init(data:)) {
            return "Image \(Int(image.size.width))×\(Int(image.size.height))"
        }
        return "Rich Text"
    }
}
