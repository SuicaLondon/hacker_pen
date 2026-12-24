public import Foundation

/// Text from Hacker News with its links, italics and code.
public struct RichText: Hashable, Sendable {
    public struct Block: Identifiable, Hashable, Sendable {
        public enum Content: Hashable, Sendable {
            case paragraph(AttributedString)
            case code(String)
        }

        /// The position in the text, which never changes after parsing.
        public let id: Int
        public let content: Content

        public var plainText: String {
            switch content {
            case .paragraph(let text): String(text.characters)
            case .code(let code): code
            }
        }
    }

    public let blocks: [Block]

    public var isEmpty: Bool { blocks.isEmpty }

    /// The paragraphs separated by blank lines.
    public var plainText: String {
        blocks.map(\.plainText).joined(separator: "\n\n")
    }

    public init(html: String) {
        var builder = Builder()
        for token in HTMLTokenizer(html) {
            builder.add(token)
        }
        blocks = builder.finish()
    }

    /// Matches every block with its paragraph in `translation`. `nil` when the numbers differ, because then the order is a guess.
    public func paired(with translation: String) -> [(original: Block, translation: String)]? {
        let paragraphs = translation
            .split(separator: /\n\s*\n/)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard paragraphs.count == blocks.count else { return nil }
        return zip(blocks, paragraphs).map { (original: $0, translation: $1) }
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
        guard
            let href, let url = URL(string: href),
            let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme)
        else { return nil }
        return url
    }

    /// Hacker News marks code by indenting it, which only wastes space on screen.
    private static func withoutCommonIndentation(_ code: String) -> String {
        var lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        lines.trim { $0.allSatisfy(\.isWhitespace) }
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

private extension Array {
    mutating func trim(while isRemovable: (Element) -> Bool) {
        while let last, isRemovable(last) { removeLast() }
        removeFirst(prefix(while: isRemovable).count)
    }
}
