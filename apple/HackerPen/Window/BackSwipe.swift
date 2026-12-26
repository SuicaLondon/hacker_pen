#if os(iOS)
import SwiftUI
import UIKit

/// Goes back with a swipe from the leading edge while the navigation bar is hidden. The system does that only when the
/// bar is visible.
struct BackSwipe: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let layoutDirection: LayoutDirection
    let goBack: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIScreenEdgePanGestureRecognizer {
        let recognizer = UIScreenEdgePanGestureRecognizer()
        recognizer.delegate = context.coordinator
        update(recognizer)
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIScreenEdgePanGestureRecognizer, context: Context) {
        update(recognizer)
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIScreenEdgePanGestureRecognizer, context: Context) {
        if recognizer.state == .began { goBack() }
    }

    private func update(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        recognizer.isEnabled = isEnabled
        recognizer.edges = layoutDirection == .leftToRight ? .left : .right
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// The article scrolls only when this turns out to be something else than a swipe from the edge.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
#endif
