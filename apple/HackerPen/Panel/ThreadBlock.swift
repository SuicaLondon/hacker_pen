import SwiftUI

/// Draws the part of a thread's block that is behind one comment, so that it is easy to see where another thread begins.
///
/// A container around all comments of a thread would load them all at once.
struct ThreadBlock: ViewModifier {
    let startsThread: Bool
    let endsThread: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Spacing.medium)
            .padding(.bottom, endsThread ? Spacing.large : 0)
            .background(.surface, in: shape)
            .padding(.bottom, endsThread ? Spacing.medium : 0)
            .readableWidth(inset: Spacing.medium)
    }

    private var shape: UnevenRoundedRectangle {
        let top: CGFloat = startsThread ? 16 : 0
        let bottom: CGFloat = endsThread ? 16 : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: top,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: top
        )
    }
}

/// Moves replies to the right and connects them to their thread with lines.
struct ThreadIndentation: ViewModifier {
    /// Deeper replies stay at this level, so that their text keeps a readable width on a phone.
    private static let maximumLevel = 8
    private static let step: CGFloat = 12

    let depth: Int

    func body(content: Content) -> some View {
        let level = min(depth, Self.maximumLevel)
        content
            .padding(.leading, CGFloat(level) * Self.step)
            .background(alignment: .leading) {
                HStack(spacing: Self.step - 1) {
                    ForEach(0..<level, id: \.self) { _ in
                        Rectangle()
                            .fill(.rule)
                            .frame(width: 1)
                    }
                }
            }
    }
}
