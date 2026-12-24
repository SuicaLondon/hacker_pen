import HackerPenKit
import SwiftUI

/// One story in a feed.
struct StoryRow: View {
    enum Size {
        /// The list has the whole width.
        case large
        /// The list is a column beside an article.
        case small
    }

    let rank: Int
    let story: Story
    let size: Size
    let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Very large text would leave only a few letters of each line.
        let cutsLongText = !textSize.isAccessibilitySize
        HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
            Text(rank, format: .number.precision(.integerLength(2...)))
                .font(.metadata)
                .foregroundStyle(isSelected ? .brand : .inkMuted)
                .accessibilityLabel("Rank \(rank)")

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(story.displayTitle)
                    .font(size == .large ? .storyTitle : .smallStoryTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(cutsLongText ? 3 : nil)
                if let host = story.host {
                    Text(host)
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(cutsLongText ? 1 : nil)
                        .truncationMode(.middle)
                }
                StoryFacts(score: story.score, commentCount: story.commentCount, date: story.date)
                    .lineLimit(cutsLongText ? 1 : nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if os(macOS)
        // Lists on the Mac leave no room above and below their rows.
        .padding(.vertical, Spacing.small)
        #endif
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Points, comments and age on one line.
private struct StoryFacts: View {
    let score: Int
    let commentCount: Int
    let date: Date

    var body: some View {
        let time = RelativeTime(from: date)
        Text("\(score) PTS · \(commentCount) COMMENTS · \(time.shortLabel)")
            .font(.metadata)
            .foregroundStyle(.inkMuted)
            .accessibilityLabel("\(score) points, \(commentCount) comments, \(time.spokenLabel)")
    }
}
