import HackerPenKit
import SwiftUI

/// The summary of the linked page, made when the reader asks for it.
struct SummaryPanel: View {
    @Bindable var article: Article

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.large) {
                Text(article.story.displayTitle)
                    .font(.headline)
                    .foregroundStyle(.inkMuted)
                    .readableWidth()
                if let summary = article.summary {
                    SummaryContent(state: summary.state) {
                        Task { await article.generateSummary() }
                    }
                    .onChange(of: summary.state) { _, state in
                        switch state {
                        case .ready: announce("Summary ready")
                        case .failed(let failure): announce(failure.message)
                        case .notRequested, .loading: break
                        }
                    }
                } else {
                    Text("Only stories with a URL can be summarized.")
                        .foregroundStyle(.inkMuted)
                        .readableWidth()
                }
            }
            .padding(.vertical, Spacing.large)
        }
        .keepsPlace(at: $article.topSummaryBlockID, first: 0)
    }
}

private struct SummaryContent: View {
    let state: AIAnswer.State
    let generate: () -> Void
    @Environment(AISettings.self) private var settings

    var body: some View {
        switch state {
        case .notRequested:
            Button(action: generate) {
                Label("Generate summary", systemImage: "sparkles")
                    .filledButtonLabel()
            }
            .buttonStyle(.borderedProminent)
            #if os(iOS)
            .controlSize(.large)
            #endif
            .readableWidth()
        case .loading:
            HStack(spacing: Spacing.medium) {
                ProgressView()
                Text("Writing your summary…")
                    .foregroundStyle(.inkMuted)
            }
            .readableWidth()
            .announcesWaiting("Writing your summary…")
        case .ready(let text):
            MarkdownView(text: MarkdownText(text))
                .typesetting(for: settings.language)
            CopyButton(title: "Copy summary", text: text)
                .readableWidth()
        case .failed(let failure):
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Label("Failed to summarize.", systemImage: "exclamationmark.triangle")
                    .font(.headline)
                    .foregroundStyle(.danger)
                Text(failure.message)
                    .foregroundStyle(.ink)
                HStack(spacing: Spacing.medium) {
                    Button("Retry summary", systemImage: "arrow.clockwise", action: generate)
                    if failure.needsSettings { SettingsButton() }
                }
                .contentButtonStyle()
            }
            .readableWidth()
        }
    }
}

private struct MarkdownView: View {
    let text: MarkdownText

    var body: some View {
        LazyVStack(spacing: Spacing.medium) {
            ForEach(text.blocks) { block in
                MarkdownBlockView(block: block)
                    .readableWidth()
            }
        }
        .scrollTargetLayout()
        .lineSpacing(3)
        .foregroundStyle(.ink)
        .tint(.brand)
        .textSelection(.enabled)
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownText.Block

    var body: some View {
        switch block.kind {
        case .heading:
            Text(block.text)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        case .paragraph:
            Text(block.text)
        case .listItem(let marker, let level):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(verbatim: marker)
                    .foregroundStyle(.brand)
                Text(block.text)
            }
            .padding(.leading, CGFloat(level) * Spacing.large)
            .accessibilityElement(children: .combine)
        }
    }
}
