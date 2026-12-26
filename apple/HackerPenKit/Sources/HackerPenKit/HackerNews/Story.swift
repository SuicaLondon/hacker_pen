public import Foundation

public struct Story: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let title: String?
    public let author: String?
    public let date: Date
    public let score: Int
    public let commentCount: Int
    /// The linked article. `nil` for text posts such as Ask HN.
    let url: URL?
    public let text: RichText?
    let commentIDs: [Int]

    /// The website the story links to, without a leading `www.`.
    public var host: String? {
        url?.host().map { String($0.trimmingPrefix("www.")) }
    }

    /// The first letter of the name of that website, such as "W" for `en.wikipedia.org`.
    public var siteInitial: String? {
        var labels = host?.split(separator: ".").dropLast() ?? []
        // The name comes before this in addresses such as `bbc.co.uk`.
        if labels.count > 1, let last = labels.last, ["ac", "co", "com", "edu", "gov", "net", "org"].contains(last) {
            labels.removeLast()
        }
        return labels.last?.first?.uppercased()
    }
}

extension Story {
    public var isPlaceholder: Bool { id < 0 }

    /// Takes the place of a story that is still loading.
    public static func placeholder(at place: Int) -> Story {
        // Titles are not all equally long.
        let titles = [
            "A title that needs one line and some of the next",
            "A title with one line",
            "A longer title that fills two lines almost to the end",
        ]
        return Story(
            id: -1 - place, title: titles[place % titles.count], author: nil, date: .now, score: 100, commentCount: 10,
            url: URL(string: "https://example.com"), text: nil, commentIDs: []
        )
    }
}

extension Story {
    /// Hacker News links are sometimes missing their scheme, and only web pages can be opened.
    static func articleURL(from string: String?) -> URL? {
        guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty else { return nil }
        let candidate = string.contains("://") ? string : "https://\(string)"
        guard
            let url = URL(string: candidate),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }
}
