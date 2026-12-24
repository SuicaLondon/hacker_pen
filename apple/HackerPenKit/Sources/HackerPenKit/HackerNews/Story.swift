public import Foundation

public struct Story: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String?
    public let author: String?
    public let date: Date
    public let score: Int
    public let commentCount: Int
    /// The linked article. `nil` for text posts such as Ask HN.
    public let url: URL?
    public let text: RichText?
    let commentIDs: [Int]

    /// The website the story links to, without a leading `www.`.
    public var host: String? {
        guard let host = url?.host() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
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
