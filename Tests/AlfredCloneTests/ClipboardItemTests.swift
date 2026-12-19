import Foundation
import Testing
@testable import AlfredClone

@Suite("ClipboardItem")
struct ClipboardItemTests {
    @Test func textPreviewAndSearchText() {
        var item = ClipboardItem(kind: .text,
                                 text: "Hello\nWorld",
                                 filePath: nil,
                                 date: Date(),
                                 appName: "Notes")
        #expect(item.previewTitle == "Hello World")
        #expect(!item.isPinned)

        item.buildSearchText()
        let search = item.searchText ?? ""
        #expect(search.contains("hello world"))
        #expect(search.contains("notes"))
        #expect(search == search.lowercased())
    }

    @Test func searchTextIsTruncated() {
        var item = ClipboardItem(kind: .text,
                                 text: String(repeating: "A", count: 10_000),
                                 filePath: nil,
                                 date: Date(),
                                 appName: nil)
        item.buildSearchText()
        // 标题 + 换行 + 2000 字符前缀，远小于原文
        #expect((item.searchText ?? "").count < 2500)
    }

    @Test func filesPreview() {
        let item = ClipboardItem(kind: .files,
                                 text: "/tmp/a.txt\n/tmp/b.txt",
                                 filePath: nil,
                                 date: Date(),
                                 appName: nil)
        #expect(item.previewTitle == "[文件] a.txt")
        #expect(item.previewSubtitle.contains("2 个项目"))
    }

    @Test func sameContent() {
        let date = Date()
        let a = ClipboardItem(kind: .text, text: "x", filePath: nil, date: date, appName: nil)
        let b = ClipboardItem(kind: .text, text: "x", filePath: nil, date: date.addingTimeInterval(5), appName: "Other")
        let c = ClipboardItem(kind: .text, text: "y", filePath: nil, date: date, appName: nil)
        #expect(a.sameContent(as: b))
        #expect(!a.sameContent(as: c))
    }

    @Test func legacyJSONDecodesWithoutNewFields() throws {
        // 模拟上一版本写出的 clipboard.json（没有 pinned / contentHash / searchText）。
        let legacy = """
        [{"id":"11111111-1111-1111-1111-111111111111","kind":"text","text":"old","date":0}]
        """
        let items = try JSONDecoder().decode([ClipboardItem].self, from: Data(legacy.utf8))
        #expect(items.count == 1)
        #expect(items[0].pinned == nil)
        #expect(!items[0].isPinned)
        #expect(items[0].contentHash == nil)
        #expect(items[0].searchText == nil)
    }

    @Test func pinnedRoundTrip() throws {
        var item = ClipboardItem(kind: .text, text: "keep", filePath: nil, date: Date(), appName: nil)
        item.pinned = true
        item.contentHash = "abc"
        let data = try JSONEncoder().encode([item])
        let decoded = try JSONDecoder().decode([ClipboardItem].self, from: data)
        #expect(decoded.count == 1)
        #expect(decoded[0].isPinned)
        #expect(decoded[0].contentHash == "abc")
    }
}
