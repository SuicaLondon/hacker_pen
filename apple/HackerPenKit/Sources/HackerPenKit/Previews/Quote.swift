import Foundation

/// A few sentences of a comment, to show what people say about a story.
public struct Quote: Hashable, Codable, Sendable {
    /// Shorter ones are often only a greeting, and longer ones take too much room beside a title.
    private static let lengths = 40...140

    public let text: String
    public let author: String?

    /// Takes the first complete sentences that say something by themselves. `nil` when there are none.
    init?(from comment: Comment) {
        let blocks = comment.text.blocks
        let quotes = blocks.lazy.compactMap { block -> String? in
            guard case .paragraph(let paragraph) = block.content else { return nil }
            return Self.sentences(from: paragraph, isBeginning: block.id == blocks.first?.id)
        }
        guard let text = quotes.first else { return nil }
        self.text = text
        author = comment.author
    }

    /// - Parameter isBeginning: Whether the comment begins with this paragraph.
    private static func sentences(from paragraph: AttributedString, isBeginning: Bool) -> String? {
        guard !beginsWithCitation(paragraph) else { return nil }
        let paragraph = String(paragraph.characters).onOneLine
        // The items of a list need the others around them.
        guard !paragraph.starts(with: /\d{1,2}[.)]\s/) else { return nil }
        var ranges: [Range<String.Index>] = []
        paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: [.bySentences, .substringNotRequired]) { _, range, _, _ in
            if let last = ranges.last, paragraph[last].endsWithShortForm {
                ranges[ranges.count - 1] = last.lowerBound..<range.upperBound
            } else {
                ranges.append(range)
            }
        }
        for start in ranges.indices {
            // Words such as "it" mean the story at the beginning of a comment, and something that a quote does not tell after that.
            guard isBeginning && start == ranges.startIndex || !paragraph[ranges[start]].pointsBack else { continue }
            let candidates = ranges[start...].lazy
                .map { paragraph[ranges[start].lowerBound..<$0.upperBound].trimmingCharacters(in: .whitespacesAndNewlines) }
                .prefix { $0.count <= lengths.upperBound }
            // As many sentences as fit.
            if let text = candidates.last(where: { $0.count >= lengths.lowerBound && $0.isComplete }) {
                return text.withoutMarks.nested
            }
        }
        return nil
    }

    /// Whether this starts with the words of somebody else. Hacker News has no format for them, so people mark them in these ways.
    private static func beginsWithCitation(_ paragraph: AttributedString) -> Bool {
        let text = String(paragraph.characters)
        let italics = paragraph.runs.prefix { $0.inlinePresentationIntent?.contains(.emphasized) == true }
            .reduce(0) { $0 + paragraph[$1.range].characters.count }
        let isInMarks = text.first == "\"" || text.first == "“"
        let marked = isInMarks ? text.dropFirst().prefix { $0 != "\"" && $0 != "”" }.count : 0
        // A few words are only important, or the name of something.
        return text.first == ">" || max(italics, marked) >= lengths.lowerBound
    }
}

extension Substring {
    /// Whether the last period does not end a sentence, as in "Mr.", "Philip K." or "U.S.".
    fileprivate var endsWithShortForm: Bool {
        contains(/(\b(Mr|Mrs|Ms|Dr|Prof|Gov|St|Jr|al|vs|approx|\p{Lu})|\w\.\w)\.\s*$/)
    }

    /// Whether this sentence begins with a word that means something in the sentence before it.
    fileprivate var pointsBack: Bool {
        guard let word = firstMatch(of: /\w+/)?.output.lowercased() else { return false }
        return Self.wordsPointingBack.contains(word)
    }

    private static let wordsPointingBack: Set<String> = [
        "it", "its", "this", "that", "these", "those", "he", "his", "she", "her", "they", "their", "both", "neither", "such", "same",
        "and", "but", "or", "nor", "so", "yet", "also", "then", "however", "therefore", "otherwise", "instead", "though", "whereas",
        "because", "which", "yes", "no",
    ]
}

extension String {
    /// Whether these are whole sentences that make sense without what comes before or after them.
    fileprivate var isComplete: Bool {
        guard let first = first(where: { !Self.openingMarks.contains($0) }), first.isUppercase || first.isNumber,
            let last = last(where: { !Self.closingMarks.contains($0) }), ".!?".contains(last)
        else { return false }
        return !contains("http") && !contains("[") && count(where: { $0 == "\"" }).isMultiple(of: 2)
            && count(where: { $0 == "(" }) == count(where: { $0 == ")" })
    }

    private static let openingMarks: Set<Character> = ["\"", "“", "‘", "'", "("]
    private static let closingMarks: Set<Character> = ["\"", "”", "’", "'", ")"]

    /// The text without the marks of `_important_` words, which Hacker News shows as they are.
    fileprivate var withoutMarks: String {
        replacing(/(^|[\s"“(])([*_]{1,2})(\w(?:[^*_]*\w)?[.,!?]?)\2(?=$|[\s"”).,!?;:])/) { match in
            // This is a name in Python, such as `__init__`.
            let isName = match.output.2 == "__" && !match.output.3.contains(" ")
            return isName ? String(match.output.0) : "\(match.output.1)\(match.output.3)"
        }
    }

    /// The text for a place between quotation marks, where others are single.
    fileprivate var nested: String {
        var isInside = false
        return String(map { character in
            switch character {
            case "“": return "‘"
            case "”": return "’"
            case "\"":
                isInside.toggle()
                return isInside ? "‘" : "’"
            default: return character
            }
        })
    }
}
