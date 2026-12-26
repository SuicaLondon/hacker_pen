import HackerPenKit
import SwiftUI

/// The stories of the feed beside an open article.
struct StoryColumn: View {
    @Bindable var store: FeedStore
    let reader: Reader
    @State private var hasScrolled = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Spacing.xSmall) {
                    ForEach(store.stories) { story in
                        ColumnStory(story: story, isOpen: story.id == reader.article?.id)
                    }
                    if store.phase == .loaded { NextPageRow(store: store) }
                }
                .padding(.horizontal, Spacing.margin - Spacing.medium)
            }
            // The column gets its size in several steps. The open story is in the middle until the reader scrolls.
            .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                // An optional ID would find nothing.
                if !hasScrolled, let id = reader.article?.id { proxy.scrollTo(id, anchor: .center) }
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { hasScrolled = true }
            }
            .onChange(of: reader.article?.id) { _, id in
                guard let id else { return }
                // Only as far as it takes to see the story.
                withAnimation(reducesMotion ? nil : .default) { proxy.scrollTo(id) }
            }
        }
        .refreshFailureBar($store.refreshFailure)
        .columnHeader(store.feed.title)
    }
}

private struct ColumnStory: View {
    private static let pictureSize = CGSize(width: 52, height: 52)

    let story: Story
    let isOpen: Bool
    @Environment(Reader.self) private var reader
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Button { reader.open(story) } label: {
            HStack(alignment: .top, spacing: Spacing.medium) {
                VStack(alignment: .leading, spacing: 6) {
                    StoryTitle(story: story, font: .columnTitle, lines: 3)
                    StoryFacts(story: story, showsHost: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !textSize.isAccessibilitySize {
                    StoryPicture(story: story, size: Self.pictureSize)
                }
            }
            .padding(Spacing.medium)
        }
        .buttonStyle(.story(isSelected: isOpen))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}
