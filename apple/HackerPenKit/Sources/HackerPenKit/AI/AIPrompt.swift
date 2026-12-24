import Foundation

/// What a model is asked to do.
struct AIPrompt: Hashable, Sendable {
    let instructions: String
    let input: String
}

extension AIPrompt {
    static func summary(of pageText: String, at url: URL, in language: TargetLanguage) -> AIPrompt {
        AIPrompt(
            instructions: """
                You summarize web pages for a Hacker News reader. \
                Be concise, factual, and preserve important technical details.
                """,
            input: """
                Summarize the following web page in \(language.rawValue). \
                Return a Markdown list of 3-6 bullet points and, after a blank line, one short takeaway.

                URL: \(url.absoluteString)

                \(pageText)
                """
        )
    }

    static func translation(of comment: String, into language: TargetLanguage, for display: TranslationDisplay) -> AIPrompt {
        let request = switch display {
        case .replaceOriginal:
            "Translate this comment into \(language.rawValue):"
        case .paragraphPairs:
            """
            Translate this comment into \(language.rawValue).
            Preserve the same paragraph count and paragraph order. \
            Return only the translated paragraphs, separated by blank lines. \
            Do not include the original text or commentary.
            """
        }
        return AIPrompt(
            instructions: """
                You translate Hacker News comments. Preserve code, URLs, \
                usernames, and quoted text. Do not add commentary.
                """,
            input: "\(request)\n\n\(comment)"
        )
    }
}
