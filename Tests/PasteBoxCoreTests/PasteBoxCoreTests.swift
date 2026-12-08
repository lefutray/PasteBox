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
}
