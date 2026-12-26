public import CoreGraphics
import Foundation
public import Observation

/// Finds pictures and a few words for the stories on a front page.
///
/// A story is complete without them, so nothing tells when they are missing.
@MainActor
@Observable
public final class Previews {
    private static let readsLinkedPagesKey = "previews.readsLinkedPages"

    /// Enough for all feeds of a day.
    private static let maximumStoryCount = 500

    /// What is known about a story.
    private struct KnownStory: Codable, Sendable {
        /// When the story was in a list for the last time.
        var date = Date.now
        var page: KnownPage?
        var quote: Quote?
    }

    private struct KnownPage: Codable, Sendable {
        /// The address in the story. Hacker News sometimes replaces it, and then nothing here is about the new page.
        let address: URL
        let content: LinkedPage
        /// `nil` until its picture has arrived.
        var look: StoryLook?
    }

    /// Whether the app may ask the linked websites for their pictures and descriptions. The reader can turn it off.
    public var readsLinkedPages: Bool {
        didSet { defaults.set(readsLinkedPages, forKey: Self.readsLinkedPagesKey) }
    }

    private let client: HackerNewsClient
    private let transport: any HTTPTransport
    private let defaults: UserDefaults
    /// `nil` keeps nothing for the next launch.
    private let file: URL?

    // A page of stories appears when they are complete. If its views observed these, each arrival would update all of them.
    @ObservationIgnored private lazy var stories = readStories()
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var runningLooks: [Story.ID: Task<StoryLook?, Never>] = [:]
    @ObservationIgnored private var runningDownloads: [URL: Task<Data?, any Error>] = [:]
    @ObservationIgnored private var runningImages: [String: Task<StoryImage, Never>] = [:]
    /// Pictures that do not exist, so that nobody asks for them again and again while the app runs.
    @ObservationIgnored private var missingFiles: Set<URL> = []
    /// The looks of pages with such a picture. It may exist when the app starts the next time.
    @ObservationIgnored private var looksForNow: [URL: StoryLook] = [:]
    private let files = NSCache<NSURL, NSData>()
    private let images = NSCache<NSString, CachedImage>()
    private let pageLimiter = RequestLimiter(places: 10)
    private let pictureLimiter = RequestLimiter(places: 10)

    init(client: HackerNewsClient, transport: any HTTPTransport, defaults: UserDefaults, folder: URL?) {
        self.client = client
        self.transport = transport
        self.defaults = defaults
        file = folder?.appending(path: "Previews.json")
        readsLinkedPages = defaults.object(forKey: Self.readsLinkedPagesKey) as? Bool ?? true
        // In bytes. A picture for the whole width of a tablet needs about eight million.
        images.totalCostLimit = 200_000_000
        files.totalCostLimit = 50_000_000
    }

    // MARK: Before a story appears

    /// What is known about a story now.
    public func preview(of story: Story) -> StoryPreview {
        var preview = StoryPreview(quote: stories[story.id]?.quote)
        if readsLinkedPages, story.url != nil {
            let page = knownPage(of: story)
            preview.look = page.flatMap(look)
            preview.teaser = StoryPreview.teaser(from: page?.content.teaser, for: story.title)
        } else {
            preview.look = .words
            preview.teaser = story.text?.prose.shortened(to: StoryPreview.maximumTeaserLength)
        }
        return preview
    }

    /// Looks for a picture and for words, so that the story can appear with them, in a place that suits it.
    ///
    /// This does not take longer than `limit`. What arrives later is there the next time.
    func prepare(_ story: Story, for limit: Duration) async {
        change(story) { $0.date = .now }
        let (waiting, end) = AsyncStream<Void>.makeStream()
        Task {
            async let look = look(of: story)
            async let quote: Void = loadQuote(about: story)
            _ = await (look, quote)
            end.finish()
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            end.finish()
        }
        for await _ in waiting {}
        timer.cancel()
    }

    private func change(_ story: Story, _ change: (inout KnownStory) -> Void) {
        change(&stories[story.id, default: KnownStory()])
        save()
    }

    private func knownPage(of story: Story) -> KnownPage? {
        stories[story.id]?.page.flatMap { $0.address == story.url ? $0 : nil }
    }

    private func look(of page: KnownPage) -> StoryLook? {
        page.look ?? looksForNow[page.address]
    }

    /// `nil` when nobody can tell now, because an answer is missing.
    private func look(of story: Story) async -> StoryLook? {
        guard readsLinkedPages, let address = story.url, let url = address.secure else { return .words }
        if let look = knownPage(of: story).flatMap(look) { return look }
        if let task = runningLooks[story.id] { return await task.value }
        let task = Task<StoryLook?, Never> {
            defer { runningLooks[story.id] = nil }
            do {
                let content = if let page = knownPage(of: story) { page.content } else { try await loadPage(at: url) }
                // The words are there even if the picture takes longer.
                var page = KnownPage(address: address, content: content)
                change(story) { $0.page = page }
                let picture = try await newData(at: content.picture)
                var look = if let picture { await PictureDecoder.look(of: picture) } else { StoryLook.words }
                let icon = look == .words ? try await newData(at: content.icon) : nil
                if let icon, await PictureDecoder.isIcon(icon) { look = .icon }
                // A file that is missing now can be there at the next launch.
                if picture == nil && content.picture != nil || look == .words && icon == nil && content.icon != nil {
                    looksForNow[address] = look
                } else {
                    page.look = look
                    change(story) { $0.page = page }
                }
                return look
            } catch {
                return nil
            }
        }
        runningLooks[story.id] = task
        return await task.value
    }

    private func loadPage(at url: URL) async throws -> LinkedPage {
        let request = Self.request(for: url)
        let (data, response) = try await pageLimiter.run { [transport] in
            try await checkPermission()
            return try await transport.head(for: request)
        }
        if response.isTemporary { throw RequestFailure.status(response.statusCode) }
        guard response.isSuccess else { return LinkedPage() }
        return await Self.read(data, encodingName: response.textEncodingName, at: response.url ?? url)
    }

    /// A request can wait for a long time before it starts, and the reader may have changed their mind.
    private func checkPermission() throws {
        if !readsLinkedPages { throw CancellationError() }
    }

    @concurrent
    private static func read(_ data: Data, encodingName: String?, at url: URL) async -> LinkedPage {
        LinkedPage(html: String(page: data, encodingName: encodingName), at: url)
    }

    /// Asks again each time, because a comment can be removed later. Hacker News is not asked twice within a minute.
    private func loadQuote(about story: Story) async {
        do {
            // The first comment can be deleted, or nothing but a link.
            for id in story.commentIDs.prefix(3) {
                guard let comment = try await client.comment(id, refresh: false), let quote = Quote(from: comment) else { continue }
                return setQuote(quote, about: story)
            }
            setQuote(nil, about: story)
        } catch {
            // Without an answer, the earlier one stays.
        }
    }

    private func setQuote(_ quote: Quote?, about story: Story) {
        if stories[story.id]?.quote != quote { change(story) { $0.quote = quote } }
    }

    // MARK: Pictures

    /// What a place shows of a story, if it is in memory.
    ///
    /// - Parameter size: In pixels.
    public func knownImage(of story: Story, filling size: CGSize) -> StoryImage? {
        guard readsLinkedPages, story.url != nil else { return .nothing }
        return images.object(forKey: Self.key(of: story, size.roundedUp) as NSString)?.image
    }

    /// A photograph if there is one, and otherwise the icon of the website, because a logo or a text is cut in a small place.
    public func image(of story: Story, filling size: CGSize) async -> StoryImage {
        if let image = knownImage(of: story, filling: size) { return image }
        let size = size.roundedUp
        let key = Self.key(of: story, size)
        if let task = runningImages[key] { return await task.value }
        let task = Task<StoryImage, Never> {
            defer { runningImages[key] = nil }
            // Without an answer, this is not the last word.
            guard let look = await look(of: story), let page = knownPage(of: story),
                let image = try? await loadImage(of: page.content, look: look, filling: size)
            else { return .nothing }
            images.setObject(CachedImage(image), forKey: key as NSString, cost: image.cost)
            return image
        }
        runningImages[key] = task
        return await task.value
    }

    private func loadImage(of page: LinkedPage, look: StoryLook, filling size: CGSize) async throws -> StoryImage {
        if look == .photo, let picture = try await picture(of: page, filling: size) { return .photo(picture) }
        do {
            if let data = try await data(at: page.icon),
                let icon = await PictureDecoder.icon(from: data, side: size.height * StoryImage.iconScale) {
                return .icon(icon)
            }
        } catch where look == .graphic {
            // The picture is better than nothing.
        }
        if look == .graphic, let picture = try await picture(of: page, filling: size) { return .graphic(picture) }
        return .nothing
    }

    private func picture(of page: LinkedPage, filling size: CGSize) async throws -> CGImage? {
        guard let data = try await data(at: page.picture) else { return nil }
        return await PictureDecoder.picture(from: data, filling: size)
    }

    /// The file at an address. `nil` when there is none. Throws when no answer arrives.
    private func data(at url: URL?) async throws -> Data? {
        guard let url else { return nil }
        if let data = files.object(forKey: url as NSURL) { return data as Data }
        if missingFiles.contains(url) { return nil }
        if let task = runningDownloads[url] { return try await task.value }
        let task = Task<Data?, any Error> {
            defer { runningDownloads[url] = nil }
            let request = Self.request(for: url)
            let (data, response) = try await pictureLimiter.run { [transport] in
                try await checkPermission()
                return try await transport.picture(for: request)
            }
            if response.isTemporary { throw RequestFailure.status(response.statusCode) }
            guard response.isSuccess else {
                missingFiles.insert(url)
                return nil
            }
            files.setObject(data as NSData, forKey: url as NSURL, cost: data.count)
            return data
        }
        runningDownloads[url] = task
        return try await task.value
    }

    /// A file that has never arrived. Without a server at its address, it does not exist.
    ///
    /// For every other file, that only means that something is in the way now, such as the login page of a hotel.
    private func newData(at url: URL?) async throws -> Data? {
        do {
            return try await data(at: url)
        } catch let error as URLError where error.hasNoServer {
            return nil
        }
    }

    private static func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.allowsConstrainedNetworkAccess = false
        return request
    }

    private static func key(of story: Story, _ size: CGSize) -> String {
        "\(story.id) \(Int(size.width))×\(Int(size.height)) \(story.url?.absoluteString ?? "")"
    }

    // MARK: The next launch

    private func readStories() -> [Story.ID: KnownStory] {
        guard let file, let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([Story.ID: KnownStory].self, from: data)) ?? [:]
    }

    /// Waits for a moment, because many previews arrive one after the other.
    private func save() {
        guard let file, saving == nil else { return }
        saving = Task {
            try? await Task.sleep(for: .seconds(1))
            saving = nil
            if stories.count > Self.maximumStoryCount {
                let latest = stories.sorted { $0.value.date > $1.value.date }.prefix(Self.maximumStoryCount)
                stories = Dictionary(uniqueKeysWithValues: latest.map { ($0.key, $0.value) })
            }
            await Self.write(stories, to: file)
        }
    }

    @concurrent
    private static func write(_ stories: [Story.ID: KnownStory], to file: URL) async {
        guard let data = try? JSONEncoder().encode(stories) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

private final class CachedImage {
    let image: StoryImage

    init(_ image: StoryImage) {
        self.image = image
    }
}

extension StoryImage {
    /// In bytes.
    fileprivate var cost: Int {
        switch self {
        case .photo(let image), .graphic(let image), .icon(let image): image.bytesPerRow * image.height
        case .nothing: 0
        }
    }
}

extension CGSize {
    /// In steps, so that a window does not need every picture again while somebody changes its size.
    fileprivate var roundedUp: CGSize {
        CGSize(width: (width / 200).rounded(.up) * 200, height: (height / 100).rounded(.up) * 100)
    }
}
