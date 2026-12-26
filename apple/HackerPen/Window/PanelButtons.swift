import HackerPenKit
import SwiftUI

/// Open and close what is beside an article: its comments, its summary, or the other stories.
struct PanelButtons: ToolbarContent {
    let article: Article
    @Bindable var reader: Reader

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Toggle(isOn: $reader[isOpen: .comments]) { CommentsLabel(count: article.story.commentCount) }
                .modifier(PanelToggleTint(isOn: reader[isOpen: .comments]))
                .help("Comments (\(article.story.commentCount))")
            Toggle(isOn: $reader[isOpen: .summary]) { SummaryLabel() }
                .modifier(PanelToggleTint(isOn: reader[isOpen: .summary]))
                .disabled(article.summary == nil)
                .help("Summary")
        }
        if reader.fitsColumn {
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                Toggle(isOn: $reader.showsNews) {
                    Label(reader.showsNews ? "Hide News" : "Show News", systemImage: "sidebar.trailing")
                }
                .modifier(PanelToggleTint(isOn: reader.showsNews))
                .help(reader.showsNews ? "Hide News" : "Show News")
            }
        }
    }
}

/// The system writes in white on the tint of a toggle that is on, which is hard to read on the light green of the app.
private struct PanelToggleTint: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        content.tint(isOn ? .inkSubtle : .ink)
    }
}

struct CommentsLabel: View {
    let count: Int

    var body: some View {
        PanelLabel(symbol: "bubble.left.and.bubble.right", text: Text(count, format: .number))
            .accessibilityLabel("Comments (\(count))")
    }
}

struct SummaryLabel: View {
    var body: some View {
        PanelLabel(symbol: "sparkles", text: Text("Summary"))
            .accessibilityLabel("Summary")
    }
}

/// Shows a text beside the symbol. Of a `Label`, a toolbar would only show the symbol.
private struct PanelLabel: View {
    let symbol: String
    let text: Text

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: symbol)
            text
                .monospacedDigit()
        }
        .padding(.horizontal, Spacing.xSmall)
        .accessibilityElement()
    }
}
