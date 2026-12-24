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
            .sheet(item: $reader.profile) { ProfileView(id: $0.id, hackerNews: reader.hackerNews) }
    }

    @ViewBuilder private var content: some View {
        if !article.comments.isEmpty {
            CommentList(article: article)
        } else {
            switch article.commentsPhase {
            case .loading:
                LoadingView(label: "Loading comments")
            case .loaded:
                EmptyStateView(title: "No comments yet", symbol: "bubble")
            case .failed(let failure):
                FailureView(title: "Failed to load comments.", message: failure.message) {
                    Button("Retry comments") { Task { await article.retryComments() } }
                }
            }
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

private struct CommentList: View {
    @Bindable var article: Article

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(article.comments) { comment in
                    CommentRow(comment: comment, article: article)
                }
                CommentListEnd(article: article)
            }
            .scrollTargetLayout()
            .padding(.horizontal, Spacing.large)
        }
        .keepsPlace(at: $article.topCommentID, first: article.comments.first?.id)
        .refreshable { await article.refreshComments() }
        .onChange(of: article.commentsPhase) { _, phase in
            // The end of the list tells the same, but it can be far away.
            if case .failed = phase { announce("Failed to load comments.") }
        }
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
