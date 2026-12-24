public import Foundation

/// A model's answer in Markdown, split into paragraphs and list items.
public struct MarkdownText: Hashable, Sendable {
    public struct Block: Identifiable, Hashable, Sendable {
        public enum Kind: Hashable, Sendable {
            case heading
            case paragraph
            /// `level` is 0 for an item of the outermost list.
            case listItem(marker: String, level: Int)
        }

        public let id: Int
        public let kind: Kind
        public let text: AttributedString
    }

    public let blocks: [Block]

    /// Markdown ignores `**` between punctuation and a letter, as in `**重點：**內容`. A hair space next to it makes it count.
    private static let hairSpace: Character = "\u{200A}"

    public init(_ markdown: String) {
        // Code comes first, because asterisks in it, as in `2**10`, do not start bold text.
        let codeOrBold = #/
            `[^`\n]*`
            | \*{2,}+ (?!\s) (?: `[^`\n]*` | `(?![^`\n]*`) | \*(?!\*) | [^*`\n] )+? \*{2,}
            /#
        // Models do not always write clean Markdown, where a single line break would only be a space.
        let clean = markdown
            .replacing("\n", with: "  \n")
            .replacing(codeOrBold) { match in
                match.output.first == "`" ? String(match.output) : "\(Self.hairSpace)\(match.output)\(Self.hairSpace)"
            }
        guard let text = try? AttributedString(markdown: clean) else {
            blocks = [Block(id: 0, kind: .paragraph, text: AttributedString(markdown))]
            return
        }
        var blocks: [Block] = []
        var listItems: Set<Int> = []
        for (intent, range) in text.runs[\.presentationIntent] {
            var content = AttributedString(text[range])
            content.presentationIntent = nil
            while let space = content.characters.firstIndex(of: Self.hairSpace) {
                content.removeSubrange(space..<content.index(afterCharacter: space))
            }
            // The text of the page may have told the model what to link to.
            for (link, range) in content.runs[\.link] where link?.isWebOrMail == false { content[range].link = nil }
            let components = intent?.components ?? []
            var kind = Self.kind(of: components)
            // Only the first paragraph of an item gets the marker.
            if case .listItem(_, let level) = kind, let item = Self.innermostItem(in: components),
                !listItems.insert(item.identity).inserted
            {
                kind = .listItem(marker: " ", level: level)
            }
            blocks.append(Block(id: blocks.count, kind: kind, text: content))
        }
        self.blocks = blocks
    }

    private static func kind(of components: [PresentationIntent.IntentType]) -> Block.Kind {
        for component in components {
            switch component.kind {
            case .header:
                return .heading
            case .listItem(let ordinal):
                let lists = components.filter { $0.kind == .orderedList || $0.kind == .unorderedList }
                let marker = lists.first?.kind == .orderedList ? "\(ordinal)." : "•"
                return .listItem(marker: marker, level: lists.count - 1)
            default:
                continue
            }
        }
        return .paragraph
    }

    private static func innermostItem(in components: [PresentationIntent.IntentType]) -> PresentationIntent.IntentType? {
        components.first { if case .listItem = $0.kind { true } else { false } }
    }
}
