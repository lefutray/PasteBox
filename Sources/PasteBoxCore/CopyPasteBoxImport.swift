import Foundation

/// JSON written by CopyPasteBox's export (another clipboard app), so its users can move to PasteBox.
private struct CopyPasteBoxExport: Decodable {
    struct Clip: Decodable {
        let content: String?
        let imagePNG: Data?  // base64 in the file, which is JSONDecoder's default Data decoding
        let imageWidth: Int?
        let imageHeight: Int?
    }

    struct Folder: Decodable {
        let name: String
        let clips: [Clip]
    }

    let version: Int
    let favorites: [Clip]
    let folders: [Folder]
}

public struct ImportError: LocalizedError {
    public let errorDescription: String?
}

extension SnippetLibrary {
    /// Reads a PasteBox snippets export or a CopyPasteBox export (favorites become a "Favorites" folder).
    /// `skipped` counts CopyPasteBox clips with neither text nor an image.
    public static func importingAny(_ data: Data) throws -> (library: SnippetLibrary, skipped: Int) {
        // Detect CopyPasteBox by its "favorites" key: its file would otherwise decode as an empty PasteBox library.
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard object?["favorites"] != nil else { return (try importing(data), 0) }

        let export = try JSONDecoder().decode(CopyPasteBoxExport.self, from: data)
        guard export.version == 1 else {
            throw ImportError(errorDescription: "CopyPasteBox export version \(export.version) is not supported, only version 1.")
        }
        var skipped = 0
        func snippets(_ clips: [CopyPasteBoxExport.Clip]) -> [Snippet] {
            clips.compactMap { clip in
                if let png = clip.imagePNG {
                    let size = clip.imageWidth.flatMap { width in clip.imageHeight.map { " \(width)×\($0)" } } ?? ""
                    return Snippet(title: "Image" + size, text: "", imagePNG: png)
                }
                guard let text = clip.content, let title = firstLine(of: text) else {
                    skipped += 1
                    return nil
                }
                return Snippet(title: title, text: text)
            }
        }
        let favorites = snippets(export.favorites)
        let folders = (favorites.isEmpty ? [] : [SnippetFolder(name: "Favorites", snippets: favorites)])
            + export.folders.map { SnippetFolder(name: $0.name, snippets: snippets($0.clips)) }
        return (SnippetLibrary(folders: folders), skipped)
    }
}

/// First non-empty line, shortened for menu titles; nil for blank text.
private func firstLine(of text: String) -> String? {
    guard let line = text.split(whereSeparator: \.isNewline)
        .map({ $0.trimmingCharacters(in: .whitespaces) })
        .first(where: { !$0.isEmpty }) else { return nil }
    return line.count > 60 ? String(line.prefix(60)) + "…" : line
}
