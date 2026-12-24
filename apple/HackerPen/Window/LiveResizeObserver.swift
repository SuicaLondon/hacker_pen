#if os(macOS)
import SwiftUI

/// Tells whether the space around it changes its size, because somebody drags an edge of the window or a column slides in or
/// out.
struct LiveResizeObserver: NSViewRepresentable {
    @Binding var isResizing: Bool

    final class ObservingView: NSView {
        var onChange: (Bool) -> Void = { _ in }

        override func viewWillStartLiveResize() {
            super.viewWillStartLiveResize()
            onChange(true)
        }

        override func viewDidEndLiveResize() {
            super.viewDidEndLiveResize()
            onChange(false)
        }
    }

    func makeNSView(context: Context) -> ObservingView { ObservingView() }

    func updateNSView(_ view: ObservingView, context: Context) {
        view.onChange = { isResizing = $0 }
    }
}
#endif
