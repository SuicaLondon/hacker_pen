import SwiftUI

extension View {
    /// For buttons inside of the content. On a phone, the standard size is too small for a finger.
    func contentButtonStyle() -> some View {
        buttonStyle(.bordered)
            #if os(iOS)
            .controlSize(.large)
            #endif
    }

    /// For a button that fills a row of a form. With the plain style, only the label of the row would react on iOS.
    func rowButtonStyle() -> some View {
        #if os(iOS)
        self
        #else
        buttonStyle(.plain)
        #endif
    }

    /// For buttons in front of a web page.
    ///
    /// Plain glass takes on the color of the page behind it, and green on a white page is hard to see.
    func floatingButtonStyle() -> some View {
        #if os(iOS)
        buttonStyle(.glassProminent)
            .tint(.surface)
        #else
        self
        #endif
    }

    /// For the text of a button that is filled with the green of the app. By itself it would be white, which is hard to
    /// read there.
    func filledButtonLabel() -> some View {
        modifier(FilledButtonLabel())
    }
}

private struct FilledButtonLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.appearsActive) private var appearsActive

    func body(content: Content) -> some View {
        content.foregroundStyle(style)
    }

    private var style: AnyShapeStyle {
        if !isEnabled { return AnyShapeStyle(.secondary) }
        #if os(macOS)
        // The button is gray while another window is in front. On an iPad it stays green.
        if !appearsActive { return AnyShapeStyle(.primary) }
        #endif
        return AnyShapeStyle(.surface)
    }
}
