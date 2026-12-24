import SwiftUI

extension View {
    /// Keeps the text at the top of a scroll view where it is when the width changes, or when another layout makes the
    /// view again.
    ///
    /// The scroll target layout has to be a lazy stack. Others lose their place when the width changes.
    ///
    /// - Parameters:
    ///   - top: The element at the top.
    ///   - first: The first element of all. What stands above it stays visible.
    func keepsPlace<ID: Hashable>(at top: Binding<ID?>, first: ID?) -> some View {
        modifier(PlaceKeeper(top: top, first: first))
    }
}

private struct PlaceKeeper<ID: Hashable>: ViewModifier {
    @Binding var top: ID?
    let first: ID?

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .scrollPosition(id: $top, anchor: .top)
                // A new view starts near the place at best, and its column can get the final width in several steps.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                    if let top, top != first { proxy.scrollTo(top, anchor: .top) }
                }
        }
    }
}
