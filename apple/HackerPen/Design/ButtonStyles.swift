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

    #if os(iOS)
    /// For buttons in front of a web page.
    ///
    /// Plain glass takes on the color of the page behind it, and green on a white page is hard to see.
    func floatingButtonStyle() -> some View {
        buttonStyle(.glassProminent)
            .tint(.surface)
    }
    #endif

    /// For the text of a button that is filled with the green of the app. By itself it would be white, which is hard to
    /// read there.
    func filledButtonLabel() -> some View {
        modifier(FilledButtonLabel())
    }
}

/// For a name or a few words that open something. They have no shape, so they react to the pointer and to the press.
struct WordsButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Words(configuration: configuration)
    }

    private struct Words: View {
        let configuration: Configuration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .underline(isHovered && isEnabled)
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

extension ButtonStyle where Self == WordsButtonStyle {
    static var words: WordsButtonStyle { WordsButtonStyle() }
}

/// For a whole story. Its background appears below the pointer and while it is pressed.
struct StoryButtonStyle: ButtonStyle {
    /// Whether this is the story that is open.
    let isSelected: Bool
    /// The same as that of the picture at the edge of the story.
    let cornerRadius: CGFloat
    /// How far the background extends beyond the story.
    let outset: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, isSelected: isSelected, cornerRadius: cornerRadius, outset: outset)
    }

    private struct Label: View {
        let configuration: Configuration
        let isSelected: Bool
        let cornerRadius: CGFloat
        let outset: CGFloat
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background {
                    RoundedRectangle(cornerRadius: cornerRadius + outset)
                        .fill(isSelected ? .highlight : isHovered || configuration.isPressed ? .surfaceMuted : .clear)
                        .padding(-outset)
                }
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

/// For a story in a block with a color of its own, which gets lighter below the pointer, and more while it is pressed.
struct BlockButtonStyle: ButtonStyle {
    let cornerRadius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, cornerRadius: cornerRadius)
    }

    private struct Label: View {
        let configuration: Configuration
        let cornerRadius: CGFloat
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(.ink)
                        .opacity(configuration.isPressed ? 0.1 : isHovered ? 0.05 : 0)
                        // The number of comments is a button of its own.
                        .allowsHitTesting(false)
                }
                .contentShape(.rect(cornerRadius: cornerRadius))
                .onHover { isHovered = $0 }
        }
    }
}

extension ButtonStyle where Self == StoryButtonStyle {
    /// - Parameters:
    ///   - cornerRadius: The same as that of the picture at the edge of the story.
    ///   - outset: How far the background extends beyond the story.
    static func story(isSelected: Bool = false, cornerRadius: CGFloat = 12, outset: CGFloat = 0) -> StoryButtonStyle {
        StoryButtonStyle(isSelected: isSelected, cornerRadius: cornerRadius, outset: outset)
    }
}

extension ButtonStyle where Self == BlockButtonStyle {
    static func block(cornerRadius: CGFloat) -> BlockButtonStyle { BlockButtonStyle(cornerRadius: cornerRadius) }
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
