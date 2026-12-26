import SwiftUI

// Colors live in Assets.xcassets/Palette, each with a light and a dark value.

/// Distances in points. A part with another measure of its own writes it where it is used.
enum Spacing {
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let xLarge: CGFloat = 24
    /// Between the parts of a page.
    static let xxLarge: CGFloat = 40
    /// Between the edge of a column and its text. Where the text is in a block, the block takes `medium` of it.
    static let margin: CGFloat = 20
}

/// Text to read. The text styles of the Mac are made for controls and too small for that. Those of iOS also follow the size
/// that the reader has chosen.
extension Font {
    #if os(macOS)
    static let reading = Font.system(size: 15)
    static let code = Font.system(size: 13, design: .monospaced)
    /// Who wrote something.
    static let name = Font.system(size: 13, weight: .semibold)
    /// What stands beside a name or below a title.
    static let detail = Font.system(size: 13)
    #else
    static let reading = Font.callout
    static let code = Font.subheadline.monospaced()
    /// Who wrote something.
    static let name = Font.subheadline.weight(.semibold)
    /// What stands beside a name or below a title.
    static let detail = Font.footnote
    #endif
}

/// Titles, from the largest to the smallest. They are in New York, like those of a newspaper.
extension Font {
    /// - Parameter isNarrow: Whether a line has room for only a few words.
    static func pageTitle(isNarrow: Bool) -> Font {
        #if os(macOS)
        .system(size: isNarrow ? 26 : 30, weight: .bold, design: .serif)
        #else
        .system(isNarrow ? .title2 : .title, design: .serif, weight: .bold)
        #endif
    }

    /// The largest text of a page.
    ///
    /// - Parameter isNarrow: Whether a line has room for only a few words.
    static func leadTitle(isNarrow: Bool) -> Font {
        #if os(macOS)
        .system(size: isNarrow ? 32 : 40, weight: .bold, design: .serif)
        #else
        .system(isNarrow ? .title : .largeTitle, design: .serif, weight: .bold)
        #endif
    }

    #if os(macOS)
    static let articleTitle = Font.system(size: 32, weight: .bold, design: .serif)
    static let featureTitle = Font.system(size: 24, weight: .bold, design: .serif)
    static let cardTitle = Font.system(size: 20, weight: .semibold, design: .serif)
    static let rowTitle = Font.system(size: 17, weight: .semibold, design: .serif)
    static let columnTitle = Font.system(size: 15, weight: .semibold, design: .serif)
    /// A few words below a title.
    static let teaser = Font.system(size: 14)
    /// The words of somebody.
    static let smallQuote = Font.system(size: 15, design: .serif)
    static let quote = Font.system(size: 16, design: .serif)
    static let cardQuote = Font.system(size: 19, design: .serif)
    static let largeQuote = Font.system(size: 23, design: .serif)
    #else
    static let articleTitle = Font.system(.title, design: .serif, weight: .bold)
    static let featureTitle = Font.system(.title2, design: .serif, weight: .bold)
    static let cardTitle = Font.system(.title3, design: .serif, weight: .semibold)
    static let rowTitle = Font.system(.headline, design: .serif)
    static let columnTitle = Font.system(.subheadline, design: .serif, weight: .semibold)
    /// A few words below a title.
    static let teaser = Font.subheadline
    /// The words of somebody.
    static let smallQuote = Font.system(.subheadline, design: .serif)
    static let quote = Font.system(.callout, design: .serif)
    static let cardQuote = Font.system(.title3, design: .serif)
    static let largeQuote = Font.system(.title2, design: .serif)
    #endif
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
    ///
    /// - Parameter inset: How far the text is from the edge of this view already, when it is in a block.
    func readableWidth(inset: CGFloat = 0) -> some View {
        frame(maxWidth: 680 + 2 * inset, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Spacing.margin - inset)
    }
}
