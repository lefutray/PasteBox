import Foundation

/// Clipboard history, newest first.
public struct History: Codable {
    public var limit: Int
    public private(set) var items: [ClipItem] = []

    public init(limit: Int) {
        self.limit = max(1, limit)
    }

    /// Adds a clip; a clip with the same content moves to the top instead of duplicating.
    public mutating func add(_ item: ClipItem) {
        items.removeAll { $0.items == item.items }
        items.insert(item, at: 0)
        trim()
    }

    public mutating func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    public mutating func clear() {
        items.removeAll()
    }

    public mutating func setLimit(_ newLimit: Int) {
        limit = max(1, newLimit)
        trim()
    }

    /// Returns nil when the file is missing or unreadable, so the caller starts fresh.
    public static func load(from url: URL) -> History? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(History.self, from: data)
    }

    public func save(to url: URL) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary  // stores Data natively instead of base64
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    private mutating func trim() {
        if items.count > limit { items.removeLast(items.count - limit) }
    }
}
