import HackerPenKit
import SwiftUI

/// Where a story comes from, its points, its comments and its age, with the symbols that readers of Hacker News know.
struct StoryFacts: View {
    /// They reach as far as the points and the age, which are no buttons.
    private static let targetInsets = EdgeInsets(top: 14, leading: 12, bottom: 14, trailing: 12)

    let story: Story
    var showsHost = true
    /// `nil` where the comments are no button of their own.
    var showComments: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.medium) {
                host
                numbers
                age
            }
            // Without this, the row shortens a number although there is room for it.
            .fixedSize()
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                host
                    // A long name gets shorter, and does not count for whether this fits.
                    .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Spacing.medium) {
                    numbers
                    age
                }
                .fixedSize()
            }
            // Very large text.
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                host
                numbers
                age
            }
        }
        .lineLimit(1)
        .font(.detail)
        .foregroundStyle(.inkMuted)
    }

    @ViewBuilder private var host: some View {
        if showsHost, let host = story.host {
            Text(host)
                .truncationMode(.middle)
        }
    }

    private var numbers: some View {
        HStack(spacing: Spacing.medium) {
            Fact(symbol: "arrowtriangle.up.fill", value: story.score)
                .foregroundStyle(story.isPopular ? .brand : .inkMuted)
                .accessibilityLabel("\(story.score) points")
            if let showComments {
                Button(action: showComments) {
                    comments
                        // The numbers alone are hard to hit.
                        .padding(Self.targetInsets)
                        .contentShape(.rect)
                }
                .buttonStyle(.words)
                .padding(Self.targetInsets.negated)
                // VoiceOver reads the number with the story, which has this action too.
                .accessibilityRepresentation { comments }
            } else {
                comments
            }
        }
    }

    private var age: some View {
        let time = RelativeTime(from: story.date)
        return Text(time.label)
            .accessibilityLabel(Text(time.spokenLabel))
    }

    private var comments: some View {
        Fact(symbol: "bubble.fill", value: story.commentCount)
            .accessibilityLabel("\(story.commentCount) comments")
    }
}

private struct Fact: View {
    let symbol: String
    let value: Int

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            Image(systemName: symbol)
                .imageScale(.small)
            Text(value, format: .number)
                .monospacedDigit()
        }
        .accessibilityElement()
    }
}

extension EdgeInsets {
    fileprivate var negated: EdgeInsets {
        EdgeInsets(top: -top, leading: -leading, bottom: -bottom, trailing: -trailing)
    }
}

extension Story {
    /// Few stories get this many points.
    fileprivate var isPopular: Bool { score >= 300 }
}
