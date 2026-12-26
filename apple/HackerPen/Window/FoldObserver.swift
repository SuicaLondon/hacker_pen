#if os(iOS)
import SwiftUI

/// Tells where the screen is folded inside this view. `nil` when it is flat.
struct FoldObserver: ViewModifier {
    @Binding var fold: CGRect?

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onGeometryChange(for: CGRect?.self) { geometry in
                // With two apps side by side, the fold is at the edge of both.
                let middle = CGRect(origin: .zero, size: geometry.size)
                    .insetBy(dx: geometry.size.width / 4, dy: geometry.size.height / 4)
                return geometry.reservedRegions(kind: .division).lazy.map(\.frame)
                    .first { middle.contains(CGPoint(x: $0.midX, y: $0.midY)) }
            } action: { fold = $0 }
        } else {
            content
        }
    }
}
#endif
