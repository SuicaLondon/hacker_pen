import SwiftUI

// Colors live in Assets.xcassets/Palette, each with a light and a dark value.

/// Distances in points. Everything is spaced with these.
enum Spacing {
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let xLarge: CGFloat = 24
}

/// The smallest comfortable size of something to press.
let minimumTargetSize: CGFloat = {
    #if os(macOS)
    24
    #else
    44
    #endif
}()

extension View {
    /// Lines that are comfortable to read, in the middle of the available width.
    ///
    /// Where a scroll view keeps its place, every element needs this for itself. Around all of them, it would change how
    /// far they are from the edge, and the scroll view would move sideways to make up for it.
    func readableWidth() -> some View {
        frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Spacing.large)
    }
}

extension Picker {
    /// Segments whose text is readable. On the Mac it is always white, also on the light green of the app.
    func segmented() -> some View {
        pickerStyle(.segmented)
            .labelsHidden()
            #if os(macOS)
            .tint(.inkSubtle)
            #endif
    }
}

extension Font {
    /// Ranks, points and times.
    static let metadata = Font.system(.caption, design: .monospaced, weight: .medium)

    /// A story title in a list that has the whole width.
    static let storyTitle = Font.title3.weight(.semibold)

    /// A story title in a list beside an article.
    static let smallStoryTitle: Font = {
        #if os(macOS)
        // Text styles are smaller on the Mac. This one has the size of `subheadline` on iPad.
        .title3.weight(.semibold)
        #else
        .subheadline.weight(.semibold)
        #endif
    }()
}
