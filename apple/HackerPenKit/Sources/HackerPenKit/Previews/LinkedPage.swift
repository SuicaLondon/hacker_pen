import Foundation

/// What a web page says about itself in its head, for readers who have not opened it yet.
struct LinkedPage: Hashable, Codable, Sendable {
    /// The picture that the page has chosen for itself.
    var picture: URL?
    /// A small square picture that stands for the website, or for the person behind the page.
    var icon: URL?
    /// One or two sentences.
    var teaser: String?
}

extension LinkedPage {
    private static let pictureNames = ["og:image:secure_url", "og:image", "og:image:url", "twitter:image", "twitter:image:src"]
    private static let teaserNames = ["og:description", "description", "twitter:description"]

    init(html: String, at url: URL) {
        var values: [String: String] = [:]
        var icons: [Icon] = []
        var base = url
        for case .startTag(let tag, let attributes) in HTMLTokenizer(html) {
            if tag == "base", let address = attributes["href"] {
                base = URL(string: address, relativeTo: url)?.absoluteURL ?? url
            } else if tag == "link", let icon = Icon(attributes, on: base) {
                icons.append(icon)
            } else if tag == "meta",
                let name = (attributes["property"] ?? attributes["name"])?.lowercased(), values[name] == nil,
                let value = attributes["content"]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                values[name] = value
            }
        }
        picture = Self.pictureNames.lazy.compactMap { values[$0] }.first
            .flatMap { URL(string: $0, relativeTo: base)?.absoluteURL.secure }
        icon = icons.max { $0.size < $1.size }?.url
        teaser = Self.teaserNames.lazy.compactMap { values[$0] }.first
        if let owner = url.repositoryOwner { describeRepository(of: owner) }
        teaser = teaser?.shortened(to: StoryPreview.maximumTeaserLength)
    }

    /// Leaves out what GitHub writes and draws for every repository, and shows who it belongs to.
    private mutating func describeRepository(of owner: String) {
        if picture?.host() == "opengraph.githubassets.com" { picture = nil }
        icon = URL(string: "https://github.com/\(owner).png?size=200")
        teaser?.replace(/\s*Contribute to \S+ development by creating an account on GitHub\.$/, with: "")
        teaser?.replace(/\s*GitHub Gist: instantly share code, notes, and snippets\.$/, with: "")
        teaser?.replace(/\s+-\s+[\w.\-]+\/[\w.\-]+$/, with: "")
    }
}

/// An icon that is large enough to be more than a mark beside a title.
private struct Icon {
    let url: URL
    /// In pixels. Those for the home screen of a phone come first, because they have a background.
    let size: Int

    init?(_ attributes: [String: String], on base: URL) {
        let kinds = attributes["rel"]?.lowercased().split(separator: " ") ?? []
        let isForHomeScreen = kinds.contains("apple-touch-icon") || kinds.contains("apple-touch-icon-precomposed")
        guard
            isForHomeScreen || kinds.contains("icon"),
            let url = attributes["href"].flatMap({ URL(string: $0, relativeTo: base)?.absoluteURL.secure }),
            // The system cannot draw the first, and the second is always small.
            !["svg", "ico"].contains(url.pathExtension.lowercased()), attributes["type"]?.contains("svg") != true
        else { return nil }
        self.url = url
        // Such as "16x16 32x32". A page can claim any number, so there is a limit.
        let width = attributes["sizes"]?.matches(of: /\d{1,4}/).compactMap { Int($0.output) }.max() ?? 0
        size = isForHomeScreen ? 10_000 + width : width
    }
}

extension URL {
    /// The same address with encryption, which the system requires. `nil` for everything that is not on the web.
    var secure: URL? {
        guard ["http", "https"].contains(scheme?.lowercased()), var components = URLComponents(url: self, resolvingAgainstBaseURL: true)
        else { return nil }
        components.scheme = "https"
        return components.url
    }

    /// Whose repository or code snippet on GitHub this is.
    fileprivate var repositoryOwner: String? {
        guard ["github.com", "gist.github.com"].contains(host()) else { return nil }
        return pathComponents.dropFirst().first
    }
}

extension Character {
    var isLetterOrNumber: Bool { isLetter || isNumber }
}

extension String {
    var onOneLine: String { split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// The text on one line, cut between two words where it is too long. `nil` when there is none.
    func shortened(to limit: Int) -> String? {
        let text = onOneLine
        guard text.count > limit else { return text.isEmpty ? nil : text }
        var start = text.prefix(limit - 1)
        let restOfWord = text[start.endIndex...].prefix { $0 != " " }
        // Some languages have no spaces between their words.
        if restOfWord.contains(where: \.isLetterOrNumber), let space = start.lastIndex(of: " "),
            start.distance(from: space, to: start.endIndex) < limit / 2 {
            start = start[..<space]
        }
        // A comma would stand beside the dots, but a closing mark belongs to an opening one.
        while let last = start.last, !last.isLetterOrNumber, !"”’)".contains(last) { start.removeLast() }
        return start.isEmpty ? nil : start + "…"
    }
}
