import HackerPenKit
import SwiftUI

/// The stories of one feed, like the front page of a newspaper.
struct FrontPage: View {
    @Bindable var store: FeedStore
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        content
            .refreshFailureBar($store.refreshFailure)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.paper)
            .navigationTitle(store.feed.title)
            // There is a larger one on the page, or in the toolbar of a phone.
            .toolbar(removing: .title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if horizontalSizeClass == .compact {
                    ToolbarItem(placement: .topBarLeading) { CompactHeader(store: store) }
                        .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItem(placement: .primaryAction) { SettingsButton() }
            }
            #endif
    }

    @ViewBuilder private var content: some View {
        switch store.phase {
        case .failed(let failure):
            FailureView(title: "Failed to load stories.", message: failure.message) {
                Button("Try again") { store.update() }
            }
        case .loaded where store.stories.isEmpty:
            ScrollView {
                EmptyStateView(title: "No stories available", symbol: "newspaper")
                    .containerRelativeFrame(.vertical)
                    .frame(maxWidth: .infinity)
            }
            .refreshable { await store.refresh() }
        case .idle, .loading, .loaded:
            #if os(iOS)
            Page(store: store, hasHeader: horizontalSizeClass != .compact)
            #else
            Page(store: store, hasHeader: true)
            #endif
        }
    }
}

extension FeedStore {
    /// How new the stories are.
    fileprivate var age: Text {
        if phase == .loading || isRefreshing { return Text("Updating…") }
        guard let date else { return Text(verbatim: "") }
        let time = Date.FormatStyle.dateTime.hour().minute()
        return Text("Updated \(date, format: Calendar.current.isDateInToday(date) ? time : time.month().day())")
    }
}

/// The name of the feed, the day, and how new the stories are.
private struct PageHeader: View {
    let store: FeedStore
    let titleFont: Font

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.large) {
                title
                Spacer(minLength: 0)
                status(Text("\(Date.now, format: .dateTime.weekday(.wide).month(.wide).day()) · \(store.age)"))
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.large) {
                title
                Spacer(minLength: 0)
                status(store.age)
            }
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                title
                    .minimumScaleFactor(0.6)
                status(store.age)
            }
        }
        .lineLimit(1)
    }

    private var title: some View {
        Text(store.feed.title)
            .font(titleFont)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func status(_ text: Text) -> some View {
        Group {
            #if os(macOS)
            // A list on the Mac cannot be pulled down to refresh it.
            Button { Task { await store.refresh() } } label: { text }
                .buttonStyle(.words)
                .help("Refresh News")
            #else
            text
            #endif
        }
        .font(.detail)
        .foregroundStyle(.inkMuted)
    }
}

#if os(iOS)
/// The same in the toolbar of a phone, where it takes no room from the stories.
private struct CompactHeader: View {
    let store: FeedStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.feed.title)
                .font(.pageTitle(isNarrow: true))
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            store.age
                .font(.caption)
                .foregroundStyle(.inkMuted)
        }
        .lineLimit(1)
        .fixedSize()
    }
}
#endif

private struct Page: View {
    /// While the first stories load, the page is as long as it will be.
    private static let placeholderCount = 20
    /// The sections count from zero.
    private static let headerID = -1

    let store: FeedStore
    let hasHeader: Bool

    @State private var pageWidth: CGFloat?
    @State private var topSectionID: FrontPageSection.ID?
    @Environment(Previews.self) private var previews
    @Environment(\.dynamicTypeSize) private var textSize
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    var body: some View {
        let layout = layout
        ScrollViewReader { proxy in
            ScrollView {
                if let layout {
                    LazyVStack(alignment: .leading, spacing: layout.sectionSpacing) {
                        if hasHeader {
                            PageHeader(store: store, titleFont: .pageTitle(isNarrow: layout.isNarrow))
                                .padding(.top, layout.topMargin)
                                .padding(.bottom, -Spacing.medium)
                                .id(Self.headerID)
                        }
                        ForEach(sections(in: layout)) { section in
                            SectionView(section: section, store: store, layout: layout)
                        }
                        if store.phase == .loaded { NextPageRow(store: store) }
                    }
                    .scrollTargetLayout()
                    .frame(width: layout.width)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, Spacing.xLarge)
                }
            }
            // Otherwise, the first story would touch the toolbar.
            .contentMargins(.top, hasHeader ? 0 : Spacing.small, for: .scrollContent)
            .scrollPosition(id: $topSectionID, anchor: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 40 } action: { _, isAtTop in
                store.isAtTop = isAtTop
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { pageWidth = $0 }
            .onChange(of: layout) { old, new in
                // The same story can be in another section now.
                guard let old, let new, let story = sections(in: old).first(where: { $0.id == topSectionID })?.stories.first,
                    let section = sections(in: new).first(where: { $0.stories.contains(story) })
                else { return }
                proxy.scrollTo(section.id, anchor: .top)
            }
            .onChange(of: store.date) { proxy.scrollTo(hasHeader ? Self.headerID : 0, anchor: .top) }
            .refreshable { await store.refresh() }
        }
        .onChange(of: previews.readsLinkedPages) { _, readsLinkedPages in
            // Until now, nobody has looked for the pictures that decide about the places.
            if readsLinkedPages { Task { await store.refresh() } }
        }
    }

    private var layout: FrontPageLayout? {
        #if os(iOS)
        let isLow = verticalSizeClass == .compact
        #else
        let isLow = false
        #endif
        return pageWidth.map { FrontPageLayout(pageWidth: $0, isLow: isLow, hasLargeText: textSize.isAccessibilitySize) }
    }

    private func sections(in layout: FrontPageLayout) -> [FrontPageSection] {
        var stories = store.stories
        if store.phase != .loaded, stories.count < Self.placeholderCount {
            stories += (stories.count..<Self.placeholderCount).map(Story.placeholder)
        }
        return FrontPageSection.sections(of: stories, columns: layout.columns) { store.preview(of: $0).look }
    }
}

/// Distances and sizes for the width of a front page.
struct FrontPageLayout: Hashable {
    /// Longer lines and larger pictures would not help anybody.
    private static let maximumWidth: CGFloat = 1_320
    #if os(macOS)
    /// The title would touch the toolbar.
    let topMargin = Spacing.large
    private static let narrowWidth: CGFloat = 1_000
    #else
    let topMargin: CGFloat = 0
    private static let narrowWidth: CGFloat = 560
    #endif

    /// How many cards are side by side.
    let columns: Int
    /// The width without the margins.
    let width: CGFloat
    let spacing: CGFloat
    let sectionSpacing: CGFloat
    /// Whether the largest titles would leave only a few words in each line.
    let isNarrow: Bool
    /// Whether the picture of the first story is beside its words. Below it, they would not fit on a phone on its side.
    let isLeadWide: Bool

    init(pageWidth: CGFloat, isLow: Bool, hasLargeText: Bool) {
        let margin: CGFloat = pageWidth < 500 ? Spacing.large : pageWidth < 900 ? 28 : Spacing.xxLarge
        width = max(200, min(pageWidth - 2 * margin, Self.maximumWidth))
        // Three also fit beside the sidebar of the smallest iPad.
        let mostColumns = width < 560 ? 1 : width < 800 ? 2 : 3
        columns = hasLargeText ? max(1, mostColumns - 1) : mostColumns
        spacing = width < 860 ? Spacing.xLarge : 28
        sectionSpacing = columns == 1 ? 28 : Spacing.xxLarge
        isNarrow = isLow || width < Self.narrowWidth
        isLeadWide = columns == 3 || isLow && columns == 2
    }

    /// The width of one of several elements side by side.
    func share(of count: Int) -> CGFloat {
        ((width - spacing * CGFloat(count - 1)) / CGFloat(count)).rounded(.down)
    }

    /// Most websites make their pictures for this shape.
    static func pictureSize(width: CGFloat) -> CGSize {
        CGSize(width: width.rounded(), height: (width / 1.91).rounded())
    }
}

private struct SectionView: View {
    let section: FrontPageSection
    let store: FeedStore
    let layout: FrontPageLayout

    var body: some View {
        switch section.kind {
        case .lead:
            LeadStory(story: section.stories[0], preview: store.preview(of: section.stories[0]), layout: layout)
                .id(section.stories[0].viewID)
        case .feature:
            // The pictures change sides from one to the next.
            FeatureStory(
                story: section.stories[0], preview: store.preview(of: section.stories[0]), layout: layout,
                isPictureFirst: !section.number.isMultiple(of: 2)
            )
            .id(section.stories[0].viewID)
        case .cards:
            HStack(alignment: .top, spacing: layout.spacing) {
                ForEach(section.stories) { story in
                    CardStory(story: story, preview: store.preview(of: story), width: layout.share(of: layout.columns))
                }
            }
            // All of them are as high as the highest one.
            .fixedSize(horizontal: false, vertical: true)
        case .rows:
            let columns = min(layout.columns, 2)
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(layout.share(of: columns)), spacing: layout.spacing, alignment: .top), count: columns),
                alignment: .leading,
                spacing: Spacing.xLarge
            ) {
                ForEach(section.stories) { story in
                    RowStory(story: story, preview: store.preview(of: story), isWide: columns > 1)
                }
            }
        }
    }
}

extension Story {
    /// Another story starts with a new view. This is no number, because the scroll view would take it for a section.
    fileprivate var viewID: String { "Story \(id)" }
}

/// Opens a story, unless it is only the place of one that is still loading.
private struct StoryButton<Label: View, Style: ButtonStyle>: View {
    let story: Story
    let style: Style
    @ViewBuilder let label: Label
    @Environment(Reader.self) private var reader

    var body: some View {
        if story.isPlaceholder {
            label
                .redacted(reason: .placeholder)
                // The number of comments is a button.
                .allowsHitTesting(false)
                // One of them speaks for all.
                .accessibilityElement()
                .accessibilityLabel("Fetching stories")
                .accessibilityHidden(story.id != Story.placeholder(at: 0).id)
        } else {
            Button { reader.open(story) } label: { label }
                .buttonStyle(style)
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: "Show comments") { reader.openComments(of: story) }
        }
    }
}

/// The first story of all, in a block of its own.
private struct LeadStory: View {
    let story: Story
    let preview: StoryPreview
    let layout: FrontPageLayout

    var body: some View {
        let font = Font.leadTitle(isNarrow: layout.isNarrow)
        StoryBlock(story: story, cornerRadius: 22) {
            if preview.look != .photo {
                WordsOnly(story: story, preview: preview, titleFont: font, isWide: layout.isLeadWide)
                    .padding(layout.columns == 1 ? Spacing.large : 32)
            } else if layout.isLeadWide {
                HStack(spacing: 0) {
                    StoryPicture(story: story, size: FrontPageLayout.pictureSize(width: layout.width / 2), fillsBlock: true)
                    WordsBesidePicture(story: story, preview: preview, titleFont: font)
                        .padding(Spacing.xLarge)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    StoryPicture(story: story, size: FrontPageLayout.pictureSize(width: layout.width), fillsBlock: true)
                    VStack(alignment: .leading, spacing: Spacing.medium) {
                        StoryTitle(story: story, font: font, lines: 5)
                        Teaser(text: preview.teaser, lines: 3)
                        CommentingFacts(story: story)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(layout.columns == 1 ? Spacing.large : Spacing.xLarge)
                }
            }
        }
    }
}

/// A single story between smaller ones.
private struct FeatureStory: View {
    let story: Story
    let preview: StoryPreview
    let layout: FrontPageLayout
    let isPictureFirst: Bool

    var body: some View {
        if layout.columns == 1 {
            CardStory(story: story, preview: preview, width: layout.width)
        } else if preview.look == .photo {
            let picture = StoryPicture(story: story, size: FrontPageLayout.pictureSize(width: layout.share(of: 2)))
            StoryButton(story: story, style: .story(cornerRadius: 16, outset: 12)) {
                HStack(alignment: .top, spacing: layout.spacing) {
                    if isPictureFirst { picture }
                    WordsBesidePicture(story: story, preview: preview, titleFont: .featureTitle)
                    if !isPictureFirst { picture }
                }
                // Beside a small picture, the words need more height than it has.
                .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            StoryBlock(story: story, cornerRadius: 16) {
                WordsOnly(story: story, preview: preview, titleFont: .featureTitle, isWide: true)
                    .padding(Spacing.xLarge)
            }
        }
    }
}

/// One of several stories side by side. The words of a story without a photograph take the place of the picture too.
private struct CardStory: View {
    let story: Story
    let preview: StoryPreview
    let width: CGFloat

    var body: some View {
        let isNarrow = width < 320
        if preview.look == .photo {
            StoryButton(story: story, style: .story(cornerRadius: 16, outset: 12)) {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    StoryPicture(story: story, size: FrontPageLayout.pictureSize(width: width))
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        StoryTitle(story: story, font: .cardTitle, lines: 4)
                        Teaser(text: preview.teaser, lines: 2)
                        CommentingFacts(story: story)
                    }
                }
                .frame(width: width, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        } else {
            StoryBlock(story: story, cornerRadius: 16) {
                CardWords(story: story, preview: preview, isNarrow: isNarrow)
                    .padding(isNarrow ? Spacing.large : Spacing.margin)
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
            }
        }
    }
}

/// A story in a block with the color of the app.
private struct StoryBlock<Content: View>: View {
    let story: Story
    let cornerRadius: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        StoryButton(story: story, style: .block(cornerRadius: cornerRadius)) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.highlight)
                .clipShape(.rect(cornerRadius: cornerRadius))
        }
    }
}

/// The words of a story beside its large picture.
private struct WordsBesidePicture: View {
    let story: Story
    let preview: StoryPreview
    let titleFont: Font

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            StoryTitle(story: story, font: titleFont, lines: 5)
            if let quote = preview.quote {
                Teaser(text: preview.teaser, lines: 3)
                CommentingFacts(story: story)
                QuoteText(quote: quote, font: .quote)
                    .padding(.top, Spacing.medium)
            } else {
                Teaser(text: preview.teaser, lines: 5, font: .reading)
                CommentingFacts(story: story)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The words of a card without a picture. They fill its place too.
private struct CardWords: View {
    let story: Story
    let preview: StoryPreview
    let isNarrow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            StoryTitle(story: story, font: isNarrow ? .cardTitle : .featureTitle, lines: 6)
            if let quote = preview.quote {
                // A few words would leave most of the card empty.
                if !isNarrow, quote.text.count < 90 { Teaser(text: preview.teaser, lines: 2) }
                QuoteText(quote: quote, font: isNarrow ? .quote : .cardQuote)
            } else {
                Teaser(text: preview.teaser, lines: 6, font: isNarrow ? .teaser : .reading)
            }
            Spacer(minLength: Spacing.xSmall)
            CommentingFacts(story: story)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The words of a large story without a picture. Its title is the largest thing there is.
private struct WordsOnly: View {
    let story: Story
    let preview: StoryPreview
    let titleFont: Font
    /// Whether there is room for a quote beside the title.
    let isWide: Bool
    /// Longer lines are hard to read.
    @ScaledMetric(relativeTo: .callout) private var lineWidth = 540

    var body: some View {
        // A few words would leave half of the block empty.
        let isQuoteBeside = isWide && (preview.quote?.text.count ?? 0) >= 80
        HStack(alignment: .top, spacing: Spacing.xxLarge) {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                StoryTitle(story: story, font: titleFont, lines: 6)
                Teaser(text: preview.teaser, lines: 4, font: .reading)
                    .frame(maxWidth: lineWidth, alignment: .leading)
                if let quote = preview.quote, !isQuoteBeside {
                    QuoteText(quote: quote, font: isWide ? .cardQuote : .quote)
                        .frame(maxWidth: lineWidth, alignment: .leading)
                }
                Spacer(minLength: Spacing.xSmall)
                CommentingFacts(story: story)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let quote = preview.quote, isQuoteBeside {
                QuoteText(quote: quote, font: .largeQuote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A story beside a small picture. Where there is none, somebody says something about it instead.
private struct RowStory: View {
    let story: Story
    let preview: StoryPreview
    /// Whether there is room for more than the title beside the picture.
    let isWide: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let size = CGSize(width: isWide ? 132 : 84, height: isWide ? 88 : 84)
        StoryButton(story: story, style: .story(outset: 12)) {
            HStack(alignment: .top, spacing: Spacing.large) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    StoryTitle(story: story, font: .rowTitle, lines: 5)
                    if !hasPicture, let quote = preview.quote {
                        QuoteText(quote: quote, font: .smallQuote, isAuthorBelow: false)
                    } else if isWide || !hasPicture {
                        Teaser(text: preview.teaser, lines: hasPicture ? 2 : 3)
                    }
                    CommentingFacts(story: story)
                }
                .frame(maxWidth: .infinity, minHeight: hasPicture ? size.height : nil, alignment: .topLeading)
                if hasPicture { StoryPicture(story: story, size: size) }
            }
        }
    }

    private var hasPicture: Bool {
        // Very large text needs the whole width.
        if textSize.isAccessibilitySize { return false }
        // Before anybody knows whether there is a picture, a place for it would look empty.
        return preview.look.map { $0 != .words } ?? (preview.quote == nil)
    }
}

struct StoryTitle: View {
    let story: Story
    let font: Font
    let lines: Int
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // The system would break the line inside of “C++”.
        Text(story.displayTitle.replacing("++", with: "+\u{2060}+"))
            .font(font)
            .foregroundStyle(.ink)
            .multilineTextAlignment(.leading)
            // Very large text would leave only a few letters of each line.
            .lineLimit(textSize.isAccessibilitySize ? nil : lines)
            // A stack that shares its height would cut it before the last line.
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The facts of a story, with a direct way to its comments.
private struct CommentingFacts: View {
    let story: Story
    @Environment(Reader.self) private var reader

    var body: some View {
        StoryFacts(story: story) { reader.openComments(of: story) }
    }
}

extension Reader {
    fileprivate func openComments(of story: Story) {
        open(story)
        show(.comments)
    }
}

/// What the linked page says about itself, or how a post begins.
private struct Teaser: View {
    let text: String?
    let lines: Int
    var font = Font.teaser

    var body: some View {
        if let text {
            Text(text)
                .font(font)
                .lineSpacing(2)
                .foregroundStyle(.inkMuted)
                .multilineTextAlignment(.leading)
                .lineLimit(lines)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// What somebody says about a story.
private struct QuoteText: View {
    let quote: Quote
    let font: Font
    /// Whether the name has its own line, and does not follow the last word.
    var isAuthorBelow = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(isAuthorBelow ? words : words + " " + author)
                .font(font)
                .lineSpacing(2)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if isAuthorBelow, quote.author != nil {
                Text(author)
                    .lineLimit(1)
            }
        }
    }

    private var words: AttributedString { AttributedString("“\(quote.text)”") }

    private var author: AttributedString {
        var author = AttributedString(quote.author ?? "")
        author.font = .name
        author.foregroundColor = .brand
        return author
    }
}

/// Loads more stories when it comes into view.
struct NextPageRow: View {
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
    }
}
