import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.medium) {
                ForEach(PrivacyPolicy.paragraphs) { paragraph in
                    Text(paragraph.text)
                        .font(paragraph.isHeading ? .rowTitle : .reading)
                        .foregroundStyle(paragraph.isHeading ? .ink : .inkMuted)
                        .padding(.top, paragraph.isHeading ? Spacing.small : 0)
                        .accessibilityAddTraits(paragraph.isHeading ? .isHeader : [])
                }
            }
            .textSelection(.enabled)
            .tint(.brand)
            .readableWidth()
            .padding(.vertical, Spacing.xLarge)
        }
        #if os(iOS)
        .background(.paper)
        #endif
    }
}

/// The text in assets/privacy_policy.txt, which all apps of the project share.
enum PrivacyPolicy {
    struct Paragraph: Identifiable {
        let id: Int
        let text: AttributedString
        let isHeading: Bool
    }

    static let paragraphs: [Paragraph] = {
        guard let url = Bundle.main.url(forResource: "privacy_policy", withExtension: "txt"),
            let policy = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return policy
            .split(separator: /\n{2,}/)
            .enumerated()
            .map { index, text in
                let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
                return Paragraph(
                    id: index,
                    text: (try? AttributedString(
                        markdown: text,
                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
                    )) ?? AttributedString(text),
                    // Headings are the only lines that do not end a sentence.
                    isHeading: !text.contains("\n") && !text.hasSuffix(".")
                )
            }
    }()
}
