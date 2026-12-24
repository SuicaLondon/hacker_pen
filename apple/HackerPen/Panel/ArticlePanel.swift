import HackerPenKit
import SwiftUI

/// The comments and the summary of an article, in a column beside it.
///
/// Their controls are not in a toolbar, because the system would put them between those of the article.
struct PanelColumn: View {
    let article: Article
    let reader: Reader

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            PanelHeader(article: article, reader: reader)
            PanelContent(article: article, reader: reader)
        }
        .background(.paper)
        #else
        PanelContent(article: article, reader: reader)
            .safeAreaBar(edge: .top) { PanelHeader(article: article, reader: reader) }
            // The same as below the feeds in the column of the stories. Otherwise the text shows through the picker.
            .scrollEdgeEffectStyle(.hard, for: .top)
            .background(.paper)
        #endif
    }
}

private struct PanelHeader: View {
    let article: Article
    let reader: Reader

    var body: some View {
        HStack(spacing: Spacing.small) {
            PanelPicker(article: article, reader: reader)
            HStack(spacing: Spacing.small) {
                if reader.panel == .comments { ReloadCommentsButton(article: article) }
                // A second cross right below the one that closes the article would be easy to confuse.
                ClosePanelButton(reader: reader, symbol: "sidebar.trailing")
            }
            .labelStyle(.iconOnly)
            #if os(macOS)
            .buttonStyle(.borderless)
            #else
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            // Like the buttons in a toolbar, they keep their size and show a large version of themselves instead.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityShowsLargeContentViewer()
            #endif
        }
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.small)
    }
}

#if os(iOS)
/// The comments and the summary of an article, with a navigation bar of their own.
struct PanelScreen: View {
    let article: Article
    let reader: Reader

    var body: some View {
        NavigationStack {
            PanelContent(article: article, reader: reader)
                .background(.paper)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { ClosePanelButton(reader: reader) }
                    ToolbarItem(placement: .principal) { PanelPicker(article: article, reader: reader) }
                    if reader.panel == .comments {
                        ToolbarItem(placement: .primaryAction) { ReloadCommentsButton(article: article) }
                    }
                }
        }
    }
}
#endif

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

private struct PanelPicker: View {
    let article: Article
    @Bindable var reader: Reader

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker(comments: Text("Comments \(article.story.commentCount)"))
            picker(comments: Text("Comments"))
        }
    }

    private func picker(comments: Text) -> some View {
        Picker("Discussion", selection: $reader.selectedPanel) {
            comments.tag(Reader.Panel.comments)
            Text("Summary").tag(Reader.Panel.summary)
        }
        .segmented()
    }
}

private struct ReloadCommentsButton: View {
    let article: Article

    var body: some View {
        let isLoading = article.commentsPhase == .loading || article.isRefreshing
        Button {
            Task { await article.refreshComments() }
        } label: {
            // A toolbar takes only the symbol out of a label, without a spinner in front of it.
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Loading comments")
            } else {
                Label("Reload comments", systemImage: "arrow.clockwise")
            }
        }
        .disabled(isLoading)
        .help("Reload comments")
    }
}

private struct ClosePanelButton: View {
    let reader: Reader
    var symbol = "xmark"

    var body: some View {
        Button("Close discussion", systemImage: symbol) { reader.isPanelOpen = false }
            .keyboardShortcut(.cancelAction)
            .help("Close discussion")
    }
}

#if os(iOS)
/// Shows the panel in front of the article, where there is no room for it on the side.
struct ArticlePanelSheet: ViewModifier {
    let article: Article
    let reader: Reader

    /// Long discussions start tall, and short summaries leave the article visible.
    @State private var detent = PresentationDetent.large

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: isPresented) {
                PanelScreen(article: article, reader: reader)
                    .presentationDetents([.medium, .large], selection: $detent)
                    .presentationContentInteraction(.scrolls)
            }
            .onChange(of: reader.panel, initial: true) { _, panel in
                detent = panel == .comments ? .large : .medium
            }
    }

    /// Makes room for the settings, and comes back after them. In front of this sheet, they would close when the layout
    /// changes, together with a key that is not saved yet.
    private var isPresented: Binding<Bool> {
        Binding {
            reader.isPanelOpen && !reader.showsSettings
        } set: { isPresented in
            if !reader.showsSettings { reader.isPanelOpen = isPresented }
        }
    }
}
#endif
