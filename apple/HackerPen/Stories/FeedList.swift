import HackerPenKit
import SwiftUI

/// The stories of one feed.
struct FeedList: View {
    @Bindable var store: FeedStore
    let rowSize: StoryRow.Size
    @Binding var selection: Story.ID?

    var body: some View {
        content
            .refreshFailureBar($store.refreshFailure)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.paper)
            .task { await store.load() }
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .idle, .loading:
            LoadingView(label: "Fetching stories")
        case .failed(let failure):
            FailureView(title: "Failed to load stories.", message: failure.message) {
                Button("Try again") { Task { await store.load() } }
            }
        case .loaded where store.stories.isEmpty:
            ScrollView {
                EmptyStateView(title: "No stories available", symbol: "newspaper")
                    .containerRelativeFrame([.horizontal, .vertical])
            }
            .refreshable { await store.refresh() }
        case .loaded:
            LoadedStories(store: store, rowSize: rowSize, selection: $selection)
        }
    }
}

private struct LoadedStories: View {
    let store: FeedStore
    let rowSize: StoryRow.Size
    @Binding var selection: Story.ID?
    @State private var screen = Screen()

    /// Where the visible rows are. Nothing observes it, because scrolling must not update any view.
    private final class Screen {
        /// The distance of every row from the upper edge of the list.
        var rowTops: [Story.ID: CGFloat] = [:]
        /// The height of the bars that cover the upper edge.
        var barHeight: CGFloat = 0
        /// A new list starts at the top, which is not where the reader was.
        var hasReturned = false

        var topStoryID: Story.ID? {
            rowTops.filter { $0.value > barHeight - 1 }.min { $0.value < $1.value }?.key
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List(selection: $selection) {
                ForEach(store.stories.enumerated(), id: \.element.id) { index, story in
                    StoryRow(rank: index + 1, story: story, size: rowSize, isSelected: story.id == selection)
                        // These come first. Around the row settings below, they would hide those from the list.
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView).minY } action: { top in
                            screen.rowTops[story.id] = top
                            rememberTopStory()
                        }
                        .onDisappear { screen.rowTops[story.id] = nil }
                        .listRowBackground(story.id == selection ? Color.highlight : Color.paper)
                        .listRowSeparatorTint(.rule)
                }
                NextPageRow(store: store)
                    .listRowBackground(Color.paper)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await store.refresh() }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { _, height in
                screen.barHeight = height
                rememberTopStory()
            }
            .onAppear { returnToTopStory(with: proxy) }
            .task {
                // The Mac guesses the heights of rows that were never on screen, so its first jump only lands nearby.
                for _ in 1...3 {
                    await Task.yield()
                    returnToTopStory(with: proxy)
                }
                screen.hasReturned = true
            }
        }
    }

    private func rememberTopStory() {
        // A hidden list has no rows. Its last place has to stay then.
        if screen.hasReturned, let id = screen.topStoryID { store.topStoryID = id }
    }

    /// Another layout, or another feed in the same column, makes a new list. One that was only hidden is still in place.
    private func returnToTopStory(with proxy: ScrollViewProxy) {
        guard !screen.hasReturned, let id = store.topStoryID, id != store.stories.first?.id else { return }
        proxy.scrollTo(id, anchor: .top)
    }
}

/// Loads more stories when it comes into view.
private struct NextPageRow: View {
    let store: FeedStore

    var body: some View {
        Group {
            switch store.nextPage {
            case .none:
                EmptyView()
            case .available, .loading:
                ProgressView()
                    .accessibilityLabel("Loading more stories")
                    .onAppear { store.loadNextPage() }
            case .failed(let failure):
                VStack(spacing: Spacing.small) {
                    Text(failure.message)
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .multilineTextAlignment(.center)
                    Button("Try again") { store.loadNextPage() }
                        .contentButtonStyle()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.large)
        .selectionDisabled()
    }
}
