import Foundation
import PasteBoxCore
import XCTest

final class PasteBoxCoreTests: XCTestCase {
    private func clip(_ text: String) -> ClipItem {
        ClipItem(title: text, items: [[PasteboardTypes.string: Data(text.utf8)]])
    }

    // MARK: History

    func testAddDedupesByMovingToTop() {
        var history = History(limit: 10)
        history.add(clip("a"))
        history.add(clip("b"))
        history.add(clip("a"))
        XCTAssertEqual(history.items.map(\.text), ["a", "b"])
    }

    func testLimitTrimsOldest() {
        var history = History(limit: 3)
        for i in 0..<5 { history.add(clip("\(i)")) }
        XCTAssertEqual(history.items.map(\.text), ["4", "3", "2"])
        history.setLimit(2)
        XCTAssertEqual(history.items.map(\.text), ["4", "3"])
    }

    func testSetLimitMinimumIsOne() {
        var history = History(limit: 5)
        history.add(clip("a"))
        history.add(clip("b"))
        history.setLimit(0)
        XCTAssertEqual(history.limit, 1)
        XCTAssertEqual(history.items.map(\.text), ["b"])
    }

    func testRemoveAndClear() {
        var history = History(limit: 5)
        let a = clip("a")
        history.add(a)
        history.add(clip("b"))
        history.remove(id: a.id)
        XCTAssertEqual(history.items.map(\.text), ["b"])
        history.clear()
        XCTAssertTrue(history.items.isEmpty)
    }

    func testSaveLoadRoundTripAndCorruptFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("history.plist")

        var history = History(limit: 5)
        history.add(ClipItem(title: "files", items: [
            [PasteboardTypes.fileURL: Data("file:///tmp/a.txt".utf8)],
            [PasteboardTypes.fileURL: Data("file:///tmp/b.txt".utf8), PasteboardTypes.png: Data([0, 1, 2, 255])],
        ]))
        history.add(clip("hello"))
        try history.save(to: url)

        let loaded = History.load(from: url)
        XCTAssertEqual(loaded?.items, history.items)
        XCTAssertEqual(loaded?.limit, 5)

        try Data("not a plist".utf8).write(to: url)
        XCTAssertNil(History.load(from: url))
        XCTAssertNil(History.load(from: dir.appendingPathComponent("missing.plist")))
    }

    // MARK: HexColor

    func testHexColorParsing() {
        for valid in ["#fff", "#FF8800", " #ff8800\n", "c0ffee"] {
            XCTAssertNotNil(HexColor.parse(valid), valid)
        }
        for invalid in ["facade", "#12", "#1234", "#ggg", "hello", ""] {
            XCTAssertNil(HexColor.parse(invalid), invalid)
        }
        XCTAssertEqual(HexColor.parse("#FF0000"), HexColor.RGB(r: 1, g: 0, b: 0))
        XCTAssertEqual(HexColor.parse("#fff"), HexColor.RGB(r: 1, g: 1, b: 1))
    }

    // MARK: ClipItem

    func testClipItemTextAndHexColor() {
        XCTAssertEqual(clip("hi").text, "hi")
        XCTAssertNil(clip("hi").hexColor)
        XCTAssertEqual(clip("#00ff00").hexColor, HexColor.RGB(r: 0, g: 1, b: 0))
        XCTAssertNil(ClipItem(title: "Image", items: [[PasteboardTypes.png: Data([1])]]).text)
    }

    // MARK: Snippets

    private func library() -> SnippetLibrary {
        SnippetLibrary(folders: [
            SnippetFolder(name: "General", snippets: [Snippet(title: "Hi", text: "Hello")]),
            SnippetFolder(name: "Work", snippets: []),
        ])
    }

    func testSnippetExportImportRoundTrip() throws {
        let lib = library()
        XCTAssertEqual(try SnippetLibrary.importing(lib.exportData()), lib)
    }

    func testImportInvalidJSONThrows() {
        XCTAssertThrowsError(try SnippetLibrary.importing(Data("{not json".utf8)))
        XCTAssertThrowsError(try SnippetLibrary.importing(Data("{\"folders\": 3}".utf8)))
    }

    func testMergeAssignsFreshIDs() {
        let original = library()
        var lib = original
        lib.merge(original)
        XCTAssertEqual(lib.folders.count, 4)
        XCTAssertNotEqual(lib.folders[2].id, original.folders[0].id)
        XCTAssertNotEqual(lib.folders[2].snippets[0].id, original.folders[0].snippets[0].id)
        XCTAssertEqual(lib.folders[2].name, "General")
        XCTAssertEqual(lib.folders[2].snippets[0].text, "Hello")
    }

    func testMoveSnippet() {
        var lib = library()
        let snippet = lib.folders[0].snippets[0]
        let work = lib.folders[1].id
        let before = lib

        lib.moveSnippet(id: UUID(), toFolder: work)
        lib.moveSnippet(id: snippet.id, toFolder: UUID())
        XCTAssertEqual(lib, before)

        lib.moveSnippet(id: snippet.id, toFolder: work)
        XCTAssertEqual(lib.folders[0].snippets, [])
        XCTAssertEqual(lib.folders[1].snippets, [snippet])
    }

    func testMergeKeepsImages() {
        var lib = SnippetLibrary(folders: [])
        lib.merge(SnippetLibrary(folders: [SnippetFolder(name: "F", snippets: [Snippet(title: "i", text: "", imagePNG: Data([1, 2]))])]))
        XCTAssertEqual(lib.folders[0].snippets[0].imagePNG, Data([1, 2]))
    }

    // MARK: CopyPasteBox import

    // Same layout as a real CopyPasteBox version 1 export, with made-up content.
    private let copyPasteBoxExport = """
    {
      "exportedAt" : "2026-12-08T17:20:41Z",
      "favorites" : [
        {"appBundleID" : "com.example.app", "content" : "first line\\nsecond", "isFavorite" : true, "timestamp" : "2026-12-08T17:09:06Z"},
        {"appBundleID" : "com.example.app", "imageHeight" : 1, "imagePNG" : "iVBORw0KGgo=", "imageWidth" : 2, "isFavorite" : true, "timestamp" : "2026-12-08T12:53:58Z"},
        {"appBundleID" : "com.example.app", "content" : "https:\\/\\/example.com\\/", "isFavorite" : true, "timestamp" : "2026-12-07T14:02:14Z"},
        {"appBundleID" : "com.example.app", "content" : "  ", "isFavorite" : true, "timestamp" : "2026-12-07T14:02:14Z"}
      ],
      "folders" : [
        {"clips" : [{"appBundleID" : "com.example.app", "content" : "inside", "isFavorite" : false, "timestamp" : "2026-12-08T17:00:00Z"}],
         "createdAt" : "2026-12-08T17:00:00Z", "id" : "6F9619FF-8B86-D011-B42D-00C04FC964FF", "name" : "Work"},
        {"clips" : [], "createdAt" : "2026-12-08T17:00:00Z", "id" : "7F9619FF-8B86-D011-B42D-00C04FC964FF", "name" : "Empty"}
      ],
      "version" : 1
    }
    """

    func testImportsCopyPasteBoxExport() throws {
        let (lib, skipped) = try SnippetLibrary.importingAny(Data(copyPasteBoxExport.utf8))
        XCTAssertEqual(skipped, 1)  // the blank favorite
        XCTAssertEqual(lib.folders.map(\.name), ["Favorites", "Work", "Empty"])
        let favorites = lib.folders[0].snippets
        XCTAssertEqual(favorites.map(\.title), ["first line", "Image 2×1", "https://example.com/"])
        XCTAssertEqual(favorites[0].text, "first line\nsecond")
        XCTAssertEqual(favorites[0].clip.text, "first line\nsecond")
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        XCTAssertEqual(favorites[1].imagePNG, png)
        XCTAssertEqual(favorites[1].clip.items, [[PasteboardTypes.png: png]])
        XCTAssertEqual(lib.folders[1].snippets.map(\.text), ["inside"])
    }

    func testImportAnyStillReadsPasteBoxExports() throws {
        let lib = library()
        let (imported, skipped) = try SnippetLibrary.importingAny(lib.exportData())
        XCTAssertEqual(imported, lib)
        XCTAssertEqual(skipped, 0)
    }

    func testCopyPasteBoxUnknownVersionThrows() {
        let v2 = copyPasteBoxExport.replacingOccurrences(of: "\"version\" : 1", with: "\"version\" : 2")
        XCTAssertThrowsError(try SnippetLibrary.importingAny(Data(v2.utf8)))
    }
}
