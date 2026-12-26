public import CoreGraphics

/// What a front page shows of a story besides its title, for readers who have not opened it yet.
public struct StoryPreview: Hashable, Sendable {
    static let maximumTeaserLength = 280

    /// `nil` when nobody knows yet.
    public var look: StoryLook?
    /// What the linked page says about itself, or how a post begins.
    public var teaser: String?
    /// What somebody says about the story.
    public var quote: Quote?

    /// What a page says about itself, unless it is little more than the title.
    static func teaser(from description: String?, for title: String?) -> String? {
        guard let description else { return nil }
        // Titles on Hacker News often end with a year or with the kind of the page.
        let title = (title ?? "").replacing(/\s*[\(\[][^\(\[]*[\)\]]$/, with: "").lettersAndDigits
        let words = description.lettersAndDigits
        let isRepetition = title.contains(words) || words.hasPrefix(title) && words.count < title.count * 3 / 2
        return isRepetition ? nil : description
    }

    /// For the place of a story that is still loading.
    static let placeholder = StoryPreview(
        look: .photo, teaser: "A few words about a story, which are as long as they are for most of the others, so about two lines."
    )
}

extension String {
    fileprivate var lettersAndDigits: String { lowercased().filter(\.isLetterOrNumber) }
}

/// What there is to see of a story, which decides about its place.
public enum StoryLook: String, Codable, Sendable {
    /// A picture with many colors, such as a photograph. It can be large.
    case photo
    /// A logo, a chart or a title in large letters, or a picture that would be blurry in a large place.
    case graphic
    /// Only the icon of the website.
    case icon
    /// Nothing at all.
    case words
}

/// What the place for a picture shows.
public enum StoryImage: Sendable {
    case photo(CGImage)
    case graphic(CGImage)
    /// Stands for the website. It is smaller than its place.
    case icon(CGImage)
    case nothing

    /// The height of an icon as a part of the height of its place.
    public static let iconScale = 0.6
}
