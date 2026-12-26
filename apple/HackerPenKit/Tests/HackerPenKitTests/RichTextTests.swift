import Foundation
import Testing
@testable import HackerPenKit

struct RichTextTests {
    @Test(arguments: ["", "   ", "<p></p>", "<i> </i>"])
    func `Text without content is empty`(html: String) {
        #expect(RichText(html: html).isEmpty)
    }

    @Test func `Paragraphs keep their order and lose their tags`() {
        let text = RichText(html: "First &amp; foremost<p>Second <b>bold</b> one</p><p>Third")
        #expect(text.blocks.map(\.plainText) == ["First & foremost", "Second bold one", "Third"])
        #expect(text.plainText == "First & foremost\n\nSecond bold one\n\nThird")
    }

    @Test func `Entities decode once, after the tags are read`() {
        let text = RichText(html: "<p>Tom &amp; Jerry said &quot;hi&quot;</p><i>&lt;ok&gt;</i> &amp;lt; &#x27;q&#39; &unknown; &")
        #expect(text.plainText == "Tom & Jerry said \"hi\"\n\n<ok> &lt; 'q' &unknown; &")
    }

    @Test func `Links keep their address`() throws {
        let text = RichText(html: #"See <a href="https:&#x2F;&#x2F;example.com&#x2F;a?x=1&amp;y=2" rel="nofollow">example.com&#x2F;a...</a> now"#)
        let paragraph = try #require(text.paragraphs.first)
        let link = try #require(paragraph.runs.first { $0.link != nil })
        #expect(link.link == URL(string: "https://example.com/a?x=1&y=2"))
        #expect(String(paragraph[link.range].characters) == "example.com/a...")
    }

    @Test(arguments: ["javascript:alert(1)", "file:///etc/passwd", "hacker-pen://settings", ""])
    func `Only web and mail addresses become links`(address: String) throws {
        let text = RichText(html: "<a href=\"\(address)\">tap</a>")
        let paragraph = try #require(text.paragraphs.first)
        #expect(paragraph.runs.allSatisfy { $0.link == nil })
    }

    @Test func `Italics and inline code are marked`() throws {
        let paragraph = try #require(RichText(html: "a <i>b</i> <code>c</code>").paragraphs.first)
        let intents = paragraph.runs.reduce(into: [:]) { $0[String(paragraph[$1.range].characters)] = $1.inlinePresentationIntent }
        #expect(intents["b"] == .emphasized)
        #expect(intents["c"] == .code)
    }

    @Test func `Code blocks keep their lines and lose the shared indentation`() {
        let text = RichText(html: "Try:<p><pre><code>  if a &lt; b {\n    run()\n  }\n</code></pre>\nDone")
        #expect(text.blocks.map(\.content) == [
            .paragraph(AttributedString("Try:")),
            .code("if a < b {\n  run()\n}"),
            .paragraph(AttributedString("Done")),
        ])
    }

    @Test(arguments: ["<", "a < b", "<a href=", "<a href='x", "<!-- never closed", "</", "<i", "1 <2"])
    func `Broken markup never fails`(html: String) {
        _ = RichText(html: html)
    }

    @Test func `A lone less-than sign is text`() {
        #expect(RichText(html: "a < b and 1 <2").plainText == "a < b and 1 <2")
    }

    @Test func `Pairs need one translation for every paragraph`() throws {
        let text = RichText(html: "One<p>Two")
        let pairs = try #require(text.paired(with: "Eins\n\n Zwei \n\n\n"))
        #expect(pairs.map(\.original.plainText) == ["One", "Two"])
        #expect(pairs.map(\.translation) == ["Eins", "Zwei"])
        #expect(text.paired(with: "Eins und zwei") == nil)
        #expect(text.paired(with: "Eins\n\nZwei\n\nDrei") == nil)
    }

    @Test func `Blank lines in code do not end a pair`() throws {
        let text = RichText(html: "One<p><pre><code>a\n\nb</code></pre>Two")
        let pairs = try #require(text.paired(with: "Eins\n\na\n\nb\n\nZwei"))
        #expect(pairs.map(\.original.plainText) == ["One", "a\n\nb", "Two"])
        #expect(pairs.map(\.translation) == ["Eins", "a\n\nb", "Zwei"])
    }

    @Test func `Paragraphs can be joined, but code stays on its own`() {
        let text = RichText(html: "One<p><i>Two</i><p><pre><code>let a = 1\n</code></pre>Three<p>Four")
        let passages = text.passages(separatedBy: "\n\n")
        #expect(passages.map(\.plainText) == ["One\n\nTwo", "let a = 1", "Three\n\nFour"])
        #expect(passages.map(\.id) == [0, 2, 3])
        #expect(text.passages(separatedBy: "").map(\.plainText) == ["OneTwo", "let a = 1", "ThreeFour"])
    }
}

struct WebPageTextTests {
    @Test func `Only readable text remains, on one line`() {
        let html = """
            <!DOCTYPE html><html><head><title>Hidden</title><style>p { color: red }</style></head>
            <body><script>if (a < b) { document.write("<p>hidden</p>") }</script>
            <h1>Launch</h1><p>Important&nbsp;article\n text.</p><svg><title>Icon</title></svg><!-- note --></body></html>
            """
        #expect(WebPageText.extract(from: html, limit: 1_000) == "Launch Important article text.")
    }

    @Test func `Optional end tags may be missing`() {
        let html = "<html><head><title>Hidden</title><body><p>One<p>Two"
        #expect(WebPageText.extract(from: html, limit: 1_000) == "One Two")
    }

    @Test func `Only an svg element can close itself`() {
        #expect(WebPageText.extract(from: "<p>One</p><svg class='a'/><p>Two</p>", limit: 1_000) == "One Two")
        #expect(WebPageText.extract(from: "<p>One</p><template/><p>Two</p>", limit: 1_000) == "One")
    }

    @Test func `Long pages are cut at the limit`() {
        let html = "<p>" + String(repeating: "word ", count: 10_000)
        #expect(WebPageText.extract(from: html, limit: 24_000).count == 24_000)
    }
}

private extension RichText {
    var paragraphs: [AttributedString] {
        blocks.compactMap { if case .paragraph(let text) = $0.content { text } else { nil } }
    }
}
