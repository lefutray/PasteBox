import Foundation

public struct Snippet: Codable, Identifiable, Hashable {
    public var id: UUID
    public var title: String
    public var text: String
    /// Set for image snippets (imported image clips); `text` is then empty.
    public var imagePNG: Data?

    public init(id: UUID = UUID(), title: String, text: String, imagePNG: Data? = nil) {
        self.id = id
        self.title = title
        self.text = text
        self.imagePNG = imagePNG
    }

    /// The snippet as a clip, so menus and pasting handle it exactly like clipboard history.
    public var clip: ClipItem {
        ClipItem(title: title, items: [imagePNG.map { [PasteboardTypes.png: $0] } ?? [PasteboardTypes.string: Data(text.utf8)]])
    }
}

public struct SnippetFolder: Codable, Identifiable, Hashable {
    public var id: UUID
    public var name: String
    public var snippets: [Snippet]

    public init(id: UUID = UUID(), name: String, snippets: [Snippet]) {
        self.id = id
        self.name = name
        self.snippets = snippets
    }
}

public struct SnippetLibrary: Codable, Equatable {
    public var folders: [SnippetFolder]

    public init(folders: [SnippetFolder]) {
        self.folders = folders
    }

    /// Returns nil when the file is missing or unreadable.
    public static func load(from url: URL) -> SnippetLibrary? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? importing(data)
    }

    public func save(to url: URL) throws {
        try exportData().write(to: url, options: .atomic)
    }

    public func exportData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Decodes untrusted input; throws on anything that is not a valid library.
    public static func importing(_ data: Data) throws -> SnippetLibrary {
        try JSONDecoder().decode(SnippetLibrary.self, from: data)
    }

    /// Appends the other library's folders with fresh ids, so re-importing never collides.
    public mutating func merge(_ other: SnippetLibrary) {
        for folder in other.folders {
            folders.append(SnippetFolder(
                name: folder.name,
                snippets: folder.snippets.map { Snippet(title: $0.title, text: $0.text, imagePNG: $0.imagePNG) }
            ))
        }
    }

    /// Moves a snippet to the end of another folder; does nothing if either id is unknown.
    public mutating func moveSnippet(id: UUID, toFolder folderID: UUID) {
        guard let target = folders.firstIndex(where: { $0.id == folderID }),
              let source = folders.firstIndex(where: { folder in folder.snippets.contains { $0.id == id } }),
              let index = folders[source].snippets.firstIndex(where: { $0.id == id }) else { return }
        let snippet = folders[source].snippets.remove(at: index)
        folders[target].snippets.append(snippet)
    }
}
