import Foundation

/// Keeps the first stories of every feed in a file, so that the next launch has something to show at once.
///
/// The system can delete the files at any time, and another version of the app may not understand them. Both are the same as a
/// first launch.
struct StoryArchive: Sendable {
    struct Page: Codable, Sendable {
        let stories: [Story]
        let remainingIDs: [Int]
        let date: Date
    }

    /// `nil` keeps nothing.
    let folder: URL?

    func page(of feed: Feed) -> Page? {
        guard let file = file(of: feed), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Page.self, from: data)
    }

    @concurrent
    func save(_ page: Page, of feed: Feed) async {
        guard let folder, let file = file(of: feed), let data = try? JSONEncoder().encode(page) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    private func file(of feed: Feed) -> URL? {
        folder?.appending(path: "\(feed.rawValue).json")
    }
}
