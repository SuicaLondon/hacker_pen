import HackerPenKit
import SwiftUI
import WebKit

/// The web page of an article, with its progress and what went wrong with it.
struct WebPageView: View {
    let page: ArticlePage
    let story: Story
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        PageContent(page: page)
            // The page before this one is still there, behind the failure.
            .accessibilityHidden(page.failure != nil)
            .overlay {
                if !page.hasContent { PageCover(story: story) }
            }
            .animation(reducesMotion ? nil : .default, value: page.hasContent)
            .overlay(alignment: .top) { PageProgress(webPage: page.webPage) }
            .overlay {
                if let failure = page.failure {
                    FailureView(title: "Unable to load this page.", message: failure.message) {
                        Button("Retry", systemImage: "arrow.clockwise") { page.retry() }
                        if case .linkNotLoaded = failure {
                            Button("Back to the page", systemImage: "arrow.uturn.backward") { page.returnToPage() }
                        }
                    }
                    .background(.paper)
                }
            }
            .onAppear { page.openElsewhere = { openURL($0) } }
    }
}

/// What is already known about the story, until its page has something to show.
private struct PageCover: View {
    let story: Story
    @Environment(Previews.self) private var previews

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            StoryTitle(story: story, font: .articleTitle, lines: 5)
            StoryFacts(story: story)
            if let teaser = previews.preview(of: story).teaser {
                Text(teaser)
                    .font(.reading)
                    .lineSpacing(3)
                    .foregroundStyle(.inkMuted)
            }
        }
        .readableWidth()
        .padding(.vertical, Spacing.xLarge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.paper)
        // The title of the screen says the same.
        .accessibilityHidden(true)
    }
}

private struct PageContent: View {
    let page: ArticlePage
    @State private var id = UUID()

    var body: some View {
        ZStack {
            if page.currentView == id {
                WebView(page.webPage)
                    // WebKit draws a white area until the page has something to show.
                    .webViewContentBackground(page.hasContent ? .automatic : .hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.paper)
        .background { TeardownObserver { page.remove(from: id) } }
        .onAppear { page.show(in: id) }
    }
}

private struct PageProgress: View {
    let webPage: WebPage

    var body: some View {
        if webPage.isLoading {
            ProgressView(value: webPage.estimatedProgress)
                .progressViewStyle(.linear)
                .accessibilityLabel("Loading page")
        }
    }
}

/// Calls its action once the views around it no longer exist. At the time of `onDisappear` they still do.
private struct TeardownObserver {
    final class Coordinator {
        private let action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        /// The other views of the same hierarchy are gone after the current turn of the main actor.
        func finish() {
            Task { action() }
        }
    }

    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }
}

#if os(macOS)
extension TeardownObserver: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {}
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.finish() }
}
#else
extension TeardownObserver: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) {}
    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.finish() }
}
#endif
