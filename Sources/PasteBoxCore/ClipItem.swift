import Foundation

/// Pasteboard type raw strings PasteBox records.
public enum PasteboardTypes {
    public static let string = "public.utf8-plain-text"
    public static let rtf = "public.rtf"
    public static let rtfd = "com.apple.flat-rtfd"
    public static let tiff = "public.tiff"
    public static let png = "public.png"
    public static let fileURL = "public.file-url"
    public static let url = "public.url"
    public static let supported = [string, rtf, rtfd, tiff, png, fileURL, url]
    /// Privacy markers that password managers set; such clips must never be recorded.
    public static let concealed = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"]
}

/// One clipboard entry: one dictionary per pasteboard item, keyed by type, so multi-file copies round-trip.
public struct ClipItem: Codable, Identifiable, Equatable {
    public let id: UUID
    public let date: Date
    public let title: String
    public let items: [[String: Data]]

    public init(id: UUID = UUID(), date: Date = Date(), title: String, items: [[String: Data]]) {
        self.id = id
        self.date = date
        self.title = title
        self.items = items
    }

    public var text: String? {
        items.first?[PasteboardTypes.string].flatMap { String(data: $0, encoding: .utf8) }
    }

    public var hexColor: HexColor.RGB? {
        text.flatMap(HexColor.parse)
    }
}
