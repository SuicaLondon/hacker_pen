import HackerPenKit
import SwiftUI

/// The comments or the summary of an article, beside or below it.
struct PanelColumn: View {
    let article: Article
    let reader: Reader

    var body: some View {
        PanelContent(article: article, reader: reader)
            // Without room for the number, the button that opened the comments still shows it.
            .columnHeader(reader.panel.title(for: article), shortTitle: reader.panel == .comments ? "Comments" : nil) {
                if reader.offersTranslation(of: article) { TranslateButton(article: article) }
                if let summary = reader.shownSummary(of: article) { CopySummaryButton(summary: summary) }
                #if os(iOS)
                Button("Close", systemImage: "xmark") { reader.isPanelOpen = false }
                    .labelStyle(.iconOnly)
                #endif
            }
            .background(.paper)
    }
}

extension View {
    /// The title and the buttons of a column beside or below an article. The short title takes the place of the long one
    /// where that does not fit beside the buttons. Where neither fits, the buttons are alone.
    ///
    /// They are not in a toolbar, because the system would put them between those of the article.
    func columnHeader(
        _ title: LocalizedStringResource, shortTitle: LocalizedStringResource? = nil,
        @ViewBuilder buttons: () -> some View = { EmptyView() }
    ) -> some View {
        let header = ColumnHeader(title: title, shortTitle: shortTitle, buttons: buttons())
        #if os(macOS)
        return VStack(spacing: 0) {
            header
            self
        }
        #else
        return safeAreaBar(edge: .top) { header }
        #endif
    }
}

private struct ColumnHeader<Buttons: View>: View {
    let title: LocalizedStringResource
    let shortTitle: LocalizedStringResource?
    let buttons: Buttons
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.small))
            : AnyLayout(HStackLayout(spacing: Spacing.small))
        layout {
            ViewThatFits(in: .horizontal) {
                Text(title)
                if let shortTitle { Text(shortTitle).accessibilityLabel(Text(title)) }
                // Above the buttons, the title can have several lines. Beside them, it would break inside its words.
                if !textSize.isAccessibilitySize {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityElement()
                        .accessibilityLabel(Text(title))
                }
            }
            .font(.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spacing.small) { buttons }
                .layoutPriority(1)
                #if os(iOS)
                .buttonStyle(.glass)
                .controlSize(.large)
                #endif
        }
        .frame(minHeight: minimumTargetSize)
        .readableWidth()
        .padding(.vertical, Spacing.small)
    }
}

extension Reader.Panel {
    fileprivate func title(for article: Article) -> LocalizedStringResource {
        switch self {
        case .comments: "\(article.story.commentCount) Comments"
        case .summary: "Summary"
        }
    }
}

extension Reader {
    fileprivate func offersTranslation(of article: Article) -> Bool {
        panel == .comments && (article.story.commentCount > 0 || !article.comments.isEmpty)
    }

    fileprivate func shownSummary(of article: Article) -> String? {
        guard panel == .summary, case .ready(let text) = article.summary?.state else { return nil }
        return text
    }
}

/// Switches the whole discussion between the original and the language of the reader.
private struct TranslateButton: View {
    let article: Article

    var body: some View {
        Button(article.prefersTranslation ? "Show original" : "Translate") {
            Task { await article.setTranslated(!article.prefersTranslation, for: .discussion) }
        }
        .disabled(article.comments.isEmpty)
    }
}

private struct CopySummaryButton: View {
    let summary: String

    var body: some View {
        CopyButton(title: "Copy", text: summary)
            .labelStyle(.titleOnly)
    }
}

private struct PanelContent: View {
    let article: Article
    let reader: Reader

    var body: some View {
        Group {
            switch reader.panel {
            case .comments: CommentsPanel(article: article)
            case .summary: SummaryPanel(article: article)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if os(iOS)
/// The comments or the summary of an article, with a navigation bar of their own.
struct PanelScreen: View {
    let article: Article
    let reader: Reader

    var body: some View {
        NavigationStack {
            PanelContent(article: article, reader: reader)
                .background(.paper)
                .navigationTitle(Text(reader.panel.title(for: article)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { reader.isPanelOpen = false }
                            .keyboardShortcut(.cancelAction)
                    }
                    if reader.offersTranslation(of: article) {
                        ToolbarItem(placement: .primaryAction) { TranslateButton(article: article) }
                    }
                    if let summary = reader.shownSummary(of: article) {
                        ToolbarItem(placement: .primaryAction) { CopySummaryButton(summary: summary) }
                    }
                }
        }
    }
}

/// Shows the panel in front of the article, where there is no room for it on the side.
struct ArticlePanelSheet: ViewModifier {
    let article: Article
    let reader: Reader
    let isEnabled: Bool

    func body(content: Content) -> some View {
        content
            // The end of a text can be scrolled above the sheet. A web page would arrange itself for the smaller window, and
            // the reader would lose the line.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isEnabled, reader.showsPanelSheet, article.page == nil {
                    Color.clear
                        .containerRelativeFrame(.vertical) { height, _ in height / 2 }
                }
            }
            // The sheet leaves together with this view. If it only closed, the panel would close too, and it has to stay open
            // for the larger window.
            .background {
                if isEnabled { PanelSheet(article: article, reader: reader) }
            }
    }
}

private struct PanelSheet: View {
    let article: Article
    let reader: Reader

    @State private var detent = PresentationDetent.medium

    var body: some View {
        Color.clear
            .sheet(isPresented: isPresented, onDismiss: { detent = .medium }) {
                PanelScreen(article: article, reader: reader)
                    .presentationDetents([.medium, .large], selection: $detent)
                    // The reader can go on with the article above it.
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationContentInteraction(.scrolls)
            }
    }

    private var isPresented: Binding<Bool> {
        Binding {
            reader.showsPanelSheet
        } set: { isPresented in
            if !reader.showsSettings { reader.isPanelOpen = isPresented }
        }
    }
}

extension Reader {
    /// Makes room for the settings, and comes back after them. In front of this sheet, they would close when the layout
    /// changes, together with a key that is not saved yet.
    fileprivate var showsPanelSheet: Bool { isPanelOpen && !showsSettings }
}
#endif
