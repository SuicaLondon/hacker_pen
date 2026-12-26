import HackerPenKit
import SwiftUI

/// The discussion of a story, in reading order.
struct CommentsPanel: View {
    @Bindable var article: Article
    @Environment(Reader.self) private var reader

    var body: some View {
        @Bindable var reader = reader
        content
            .refreshFailureBar($article.refreshFailure)
            .modifier(TranslationAlert(article: article))
            .sheet(item: $reader.profile) { ProfileView(id: $0.id, hackerNews: reader.hackerNews) }
    }

    @ViewBuilder private var content: some View {
        switch article.commentsPhase {
        case .failed(let failure) where article.comments.isEmpty:
            FailureView(title: "Failed to load comments.", message: failure.message) {
                Button("Retry comments") { Task { await article.retryComments() } }
            }
        case .loaded where article.comments.isEmpty:
            ScrollView {
                EmptyStateView(title: "No comments yet", symbol: "bubble")
                    .containerRelativeFrame(.vertical)
                    .frame(maxWidth: .infinity)
            }
            .refreshable { await article.refreshComments() }
        case .loading, .loaded, .failed:
            // Every discussion begins at its first comment, or where the reader has left it.
            CommentList(article: article).id(article)
        }
    }
}

extension Reader {
    fileprivate struct Profile: Identifiable {
        let id: String
    }

    fileprivate var profile: Profile? {
        get { profileID.map(Profile.init) }
        set { profileID = newValue?.id }
    }
}

/// Says why the comments stay as they were written.
private struct TranslationAlert: ViewModifier {
    let article: Article
    @Environment(Reader.self) private var reader
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    func body(content: Content) -> some View {
        content.alert(
            "Could not translate.",
            isPresented: isPresented,
            presenting: article.translationFailure
        ) { failure in
            if failure.needsSettings {
                Button("Open settings") {
                    #if os(macOS)
                    openSettings()
                    #else
                    reader.showsSettings = true
                    #endif
                }
                Button("Not now", role: .cancel) {}
            }
        } message: { failure in
            Text(failure.message)
        }
    }

    private var isPresented: Binding<Bool> {
        Binding {
            article.translationFailure != nil
        } set: { isPresented in
            if !isPresented { article.translationFailure = nil }
        }
    }
}

private struct CommentList: View {
    private static let placeholderCount = 6

    @Bindable var article: Article

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(article.comments) { comment in
                    CommentRow(comment: comment, article: article)
                }
                if article.comments.isEmpty {
                    ForEach(0..<Self.placeholderCount, id: \.self) { CommentPlaceholder(index: $0) }
                } else {
                    CommentListEnd(article: article)
                }
            }
            .scrollTargetLayout()
            .padding(.top, Spacing.xSmall)
        }
        .keepsPlace(at: $article.topCommentID, first: article.comments.first?.id)
        .refreshable { await article.refreshComments() }
        .onChange(of: article.commentsPhase) { _, phase in
            // The end of the list tells the same, but it can be far away.
            if case .failed = phase { announce("Failed to load comments.") }
        }
    }
}

/// Takes the place of a comment that is still loading.
private struct CommentPlaceholder: View {
    private static let texts = [
        "A comment that fills a little more than one line of a phone.",
        "A longer comment. It has a few sentences, so it needs three or four lines on a phone, and fewer of them on a screen that is wider.",
        "A short comment.",
    ]

    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(verbatim: "username 1h ago")
                .font(.name)
            Text(verbatim: Self.texts[index % Self.texts.count])
                .font(.reading)
        }
        .foregroundStyle(.ink)
        .redacted(reason: .placeholder)
        .padding(.top, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ThreadBlock(startsThread: true, endsThread: true))
        // One of them speaks for all.
        .accessibilityElement()
        .accessibilityLabel("Loading comments")
        .accessibilityHidden(index > 0)
    }
}

/// Tells whether more comments follow the ones above.
private struct CommentListEnd: View {
    let article: Article

    var body: some View {
        switch article.commentsPhase {
        case .loading:
            ProgressView("Loading comments")
                .foregroundStyle(.inkMuted)
                .padding(Spacing.xLarge)
        case .loaded:
            Color.clear
                .frame(height: Spacing.large)
        case .failed(let failure):
            VStack(spacing: Spacing.small) {
                Text(failure.message)
                    .font(.footnote)
                    .foregroundStyle(.danger)
                    .multilineTextAlignment(.center)
                Button("Retry comments") { Task { await article.retryComments() } }
                    .contentButtonStyle()
            }
            .padding(Spacing.xLarge)
        }
    }
}
