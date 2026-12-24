import Foundation

/// Reads public Hacker News data.
///
/// Answers are kept in memory for a minute, so going back to a feed or an article does not ask again.
public struct HackerNewsClient: Sendable {
    private enum Item: Sendable {
        case story(Story)
        case comment(Comment)
        /// Deleted, dead, missing, or a kind the app does not show, such as a job.
        case hidden
    }

    private let transport: any HTTPTransport
    private let storyIDs = RequestCache<Feed, [Int]>(lifetime: .seconds(60), capacity: Feed.allCases.count)
    private let items = RequestCache<Int, Item>(lifetime: .seconds(60), capacity: 4_000)
    private let profiles = RequestCache<String, UserProfile?>(lifetime: .seconds(60), capacity: 200)

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    /// The IDs in a feed, best first. Hacker News returns up to 500.
    func storyIDs(in feed: Feed, refresh: Bool = false) async throws -> [Int] {
        try await storyIDs.value(for: feed, refresh: refresh) {
            try await fetch([Int].self, from: feed.path) ?? []
        }
    }

    /// Loads stories at the same time and returns them in the order of `ids`, leaving out everything that is not a visible story.
    func stories(_ ids: some Collection<Int>, refresh: Bool = false) async throws -> [Story] {
        try await withThrowingTaskGroup(of: (Int, Story?).self) { group in
            for (offset, id) in ids.enumerated() {
                group.addTask { (offset, try await story(id, refresh: refresh)) }
            }
            var stories: [(offset: Int, story: Story)] = []
            for try await (offset, story) in group {
                if let story { stories.append((offset, story)) }
            }
            return stories.sorted { $0.offset < $1.offset }.map(\.story)
        }
    }

    func story(_ id: Int, refresh: Bool = false) async throws -> Story? {
        guard case .story(let story) = try await item(id, refresh: refresh) else { return nil }
        return story
    }

    func comment(_ id: Int, refresh: Bool = false) async throws -> Comment? {
        guard case .comment(let comment) = try await item(id, refresh: refresh) else { return nil }
        return comment
    }

    /// `nil` means that Hacker News has no such user.
    public func profile(_ id: String, refresh: Bool = false) async throws -> UserProfile? {
        try await profiles.value(for: id, refresh: refresh) {
            try await fetch(UserPayload.self, from: "user/\(id).json")?.profile
        }
    }

    private func item(_ id: Int, refresh: Bool) async throws -> Item {
        try await items.value(for: id, refresh: refresh) {
            guard let payload = try await fetch(ItemPayload.self, from: "item/\(id).json") else { return .hidden }
            if let story = payload.story { return .story(story) }
            if let comment = payload.comment { return .comment(comment) }
            return .hidden
        }
    }

    /// Hacker News answers `null` with status 200 for things it does not have.
    @concurrent
    private func fetch<Payload: Decodable & Sendable>(_: Payload.Type, from path: String) async throws -> Payload? {
        let url = URL(string: "https://hacker-news.firebaseio.com/v0/")!.appending(path: path)
        let (data, response) = try await transport.send(URLRequest(url: url))
        guard response.statusCode == 200 else { throw RequestFailure.status(response.statusCode) }
        return try JSONDecoder().decode(Payload?.self, from: data)
    }
}

private struct ItemPayload: Decodable, Sendable {
    let id: Int
    let type: String?
    let by: String?
    let time: TimeInterval?
    let title: String?
    let text: String?
    let url: String?
    let score: Int?
    let descendants: Int?
    let kids: [Int]?
    let deleted: Bool?
    let dead: Bool?

    private var isVisible: Bool { deleted != true && dead != true }
    private var date: Date { Date(timeIntervalSince1970: time ?? 0) }

    var story: Story? {
        guard isVisible, type == nil || type == "story" else { return nil }
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let text = text.map(RichText.init(html:))
        return Story(
            id: id,
            title: title.isEmpty ? nil : title,
            author: by,
            date: date,
            score: score ?? 0,
            commentCount: descendants ?? 0,
            url: Story.articleURL(from: url),
            text: text?.isEmpty == false ? text : nil,
            commentIDs: kids ?? []
        )
    }

    var comment: Comment? {
        guard isVisible, type == "comment" else { return nil }
        return Comment(id: id, author: by, date: date, text: RichText(html: text ?? ""), replyIDs: kids ?? [])
    }
}

private struct UserPayload: Decodable, Sendable {
    let id: String
    let created: TimeInterval?
    let karma: Int?
    let about: String?
    let submitted: [Int]?

    var profile: UserProfile {
        let about = about.map(RichText.init(html:))
        return UserProfile(
            id: id,
            joined: Date(timeIntervalSince1970: created ?? 0),
            karma: karma ?? 0,
            about: about?.isEmpty == false ? about : nil,
            submissionCount: submitted?.count ?? 0
        )
    }
}
