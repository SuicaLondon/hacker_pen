public import Foundation

/// Text from Hacker News with its links, italics and code.
public struct RichText: Hashable, Codable, Sendable {
    public struct Block: Identifiable, Hashable, Codable, Sendable {
        public enum Content: Hashable, Codable, Sendable {
            case paragraph(AttributedString)
            case code(String)
        }

        /// The position in the text, which never changes after parsing.
        public let id: Int
        public let content: Content

        var plainText: String {
            switch content {
            case .paragraph(let text): String(text.characters)
            case .code(let code): code
            }
        }
    }

    public let blocks: [Block]

    var isEmpty: Bool { blocks.isEmpty }

    /// The paragraphs separated by blank lines.
    public var plainText: String {
        blocks.map(\.plainText).joined(separator: "\n\n")
    }

    /// The paragraphs without the code between them.
    var prose: String {
        blocks.compactMap { if case .paragraph(let text) = $0.content { String(text.characters) } else { nil } }
            .joined(separator: "\n\n")
    }

    init(html: String) {
        var builder = Builder()
        for token in HTMLTokenizer(html) {
            builder.add(token)
        }
        blocks = builder.finish()
    }

    /// The blocks with neighboring paragraphs joined, because readers can only select and copy inside of one text.
    public func passages(separatedBy separator: AttributedString) -> [Block] {
        blocks.reduce(into: []) { passages, block in
            if case .paragraph(let text) = block.content, let last = passages.last, case .paragraph(let start) = last.content {
                passages[passages.count - 1] = Block(id: last.id, content: .paragraph(start + separator + text))
            } else {
                passages.append(block)
            }
        }
    }

    /// Matches every block with its part of `translation`. `nil` when the number of paragraphs differs, because then the order is a guess.
    public func paired(with translation: String) -> [(original: Block, translation: String)]? {
        var paragraphs = translation.paragraphs[...]
        var pairs: [(original: Block, translation: String)] = []
        for block in blocks {
            // Blank lines in code look like the end of a paragraph too.
            let count = block.plainText.paragraphs.count
            guard paragraphs.count >= count else { return nil }
            pairs.append((block, paragraphs.prefix(count).joined(separator: "\n\n")))
            paragraphs = paragraphs.dropFirst(count)
        }
        return paragraphs.isEmpty ? pairs : nil
    }
}

private extension String {
    /// The parts between blank lines.
    var paragraphs: [String] {
        split(separator: /\n\s*\n/)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

private struct Builder {
    private var contents: [RichText.Block.Content] = []
    private var paragraph = AttributedString()
    private var code: String?
    private var italicDepth = 0
    private var inlineCodeDepth = 0
    private var link: URL?

    mutating func add(_ token: HTMLTokenizer.Token) {
        switch token {
        case .text(let text):
            append(text)
        case .startTag(let name, let attributes):
            switch name {
            case "p": endParagraph()
            case "br": append("\n")
            case "i", "em": italicDepth += 1
            case "code": inlineCodeDepth += 1
            case "a": link = Self.link(from: attributes["href"])
            case "pre":
                endParagraph()
                code = ""
            default: break
            }
        case .endTag(let name):
            switch name {
            case "p": endParagraph()
            case "i", "em": italicDepth = max(0, italicDepth - 1)
            case "code": inlineCodeDepth = max(0, inlineCodeDepth - 1)
            case "a": link = nil
            case "pre": endCode()
            default: break
            }
        }
    }

    mutating func finish() -> [RichText.Block] {
        endCode()
        endParagraph()
        return contents.enumerated().map { RichText.Block(id: $0.offset, content: $0.element) }
    }

    private mutating func append(_ text: String) {
        if code != nil {
            code? += text
            return
        }
        var run = AttributedString(text)
        var intent = InlinePresentationIntent()
        if italicDepth > 0 { intent.insert(.emphasized) }
        if inlineCodeDepth > 0 { intent.insert(.code) }
        if !intent.isEmpty { run.inlinePresentationIntent = intent }
        run.link = link
        paragraph += run
    }

    private mutating func endParagraph() {
        let text = paragraph.trimmed()
        if !text.characters.isEmpty { contents.append(.paragraph(text)) }
        paragraph = AttributedString()
    }

    private mutating func endCode() {
        guard let code else { return }
        self.code = nil
        // An unclosed `<code>` must not change the text that follows.
        inlineCodeDepth = 0
        let text = Self.withoutCommonIndentation(code)
        if !text.isEmpty { contents.append(.code(text)) }
    }

    private static func link(from href: String?) -> URL? {
        href.flatMap(URL.init(string:)).flatMap { $0.isWebOrMail ? $0 : nil }
    }

    /// Hacker News marks code by indenting it, which only wastes space on screen.
    private static func withoutCommonIndentation(_ code: String) -> String {
        var lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        while lines.last?.allSatisfy(\.isWhitespace) == true { lines.removeLast() }
        lines.trimPrefix { $0.allSatisfy(\.isWhitespace) }
        let indentation = lines
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .map { $0.prefix { $0 == " " }.count }
            .min() ?? 0
        return lines.map { $0.dropFirst(indentation) }.joined(separator: "\n")
    }
}

private extension AttributedString {
    func trimmed() -> AttributedString {
        guard
            let start = characters.firstIndex(where: { !$0.isWhitespace }),
            let end = characters.lastIndex(where: { !$0.isWhitespace })
        else { return AttributedString() }
        return AttributedString(self[start...end])
    }
}

extension URL {
    /// The addresses that links in text from other people may have.
    var isWebOrMail: Bool {
        ["http", "https", "mailto"].contains(scheme?.lowercased())
    }
}
