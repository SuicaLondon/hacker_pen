import Foundation
import Testing

@testable import HackerPenKit

struct MarkdownTextTests {
    private func summary(of markdown: String) -> [String] {
        MarkdownText(markdown).blocks.map { block in
            let text = String(block.text.characters)
            return switch block.kind {
            case .heading: "# \(text)"
            case .paragraph: text
            case .listItem(let marker, let level): String(repeating: "  ", count: level) + "\(marker) \(text)"
            }
        }
    }

    @Test func `Bullet points and the takeaway become separate blocks`() {
        let markdown = """
            - **Speed**: twice as fast
            - Uses `io_uring`

            **Takeaway:** worth a look.
            """
        #expect(summary(of: markdown) == ["• Speed: twice as fast", "• Uses io_uring", "Takeaway: worth a look."])
    }

    @Test func `Headings, numbers and nested items keep their structure`() {
        let markdown = """
            ## Summary

            1. First
               - Detail
            2. Second
            """
        #expect(summary(of: markdown) == ["# Summary", "1. First", "  • Detail", "2. Second"])
    }

    @Test func `A second paragraph of an item gets no marker of its own`() {
        #expect(summary(of: "- One\n\n  More\n- Two") == ["• One", "  More", "• Two"])
    }

    @Test(arguments: [
        ("- **Speed**: fast", ["Speed"]),
        ("- **效能提升：**新版本快兩倍。", ["效能提升："]),
        ("支援**「離線模式」**與**同步**功能", ["「離線模式」", "同步"]),
        ("Use `f(**a)**2` and **this**.", ["this"]),
        ("`**kwargs` 會傳遞**具名參數**給函式。", ["具名參數"]),
        ("**5*3 的結果**是**15**", ["5*3 的結果", "15"]),
    ])
    func `Bold text keeps its emphasis, even next to Chinese punctuation`(markdown: String, expected: [String]) throws {
        let block = try #require(MarkdownText(markdown).blocks.first)
        let bold = block.text.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        #expect(bold.map { String(block.text[$0.range].characters) } == expected)
        #expect(bold.isEmpty || !String(block.text.characters).contains("\u{200A}"))
    }

    @Test func `Bold text in italics keeps both`() throws {
        let block = try #require(MarkdownText("***Fast*** and light").blocks.first)
        #expect(String(block.text.characters) == "Fast and light")
        #expect(block.text.runs.first?.inlinePresentationIntent == [.stronglyEmphasized, .emphasized])
    }

    @Test func `Single line breaks stay, because models do not always write Markdown`() {
        #expect(summary(of: "• One\n• Two") == ["• One\n• Two"])
        #expect(summary(of: "- One\n- Two\nTakeaway") == ["• One", "• Two\nTakeaway"])
    }

    @Test func `Only web and mail addresses become links`() {
        let text = MarkdownText("[a](https://example.com) [b](mailto:a@example.com) [c](shortcuts://run) [d](javascript:x)")
        #expect(text.blocks[0].text.runs.compactMap(\.link?.scheme) == ["https", "mailto"])
        #expect(summary(of: "[c](shortcuts://run)") == ["c"])
    }

    @Test func `Plain text stays as it is`() {
        #expect(summary(of: "一句話。") == ["一句話。"])
    }
}
