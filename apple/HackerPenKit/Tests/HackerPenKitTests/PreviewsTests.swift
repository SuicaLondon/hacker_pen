import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import HackerPenKit

@MainActor
struct PreviewsTests {
    /// What a picture looks like.
    enum Drawing {
        /// Many fields, each with another color.
        case photo
        /// A dark field on a light one.
        case logo
        /// A dark field on nothing.
        case shape
    }

    private let server = FakeServer()
    private let defaults = UserDefaults.temporary()
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private let head = """
        <meta property="og:image" content="https://example.com/cat.png"><link rel="apple-touch-icon" href="/icon.png">
        <meta name="description" content="Words">
        """
    private let words = "This is long enough to say something about a story."

    private func previews(folder: URL? = nil) -> Previews {
        Previews(client: HackerNewsClient(transport: server), transport: server, defaults: defaults, folder: folder)
    }

    private func story(_ id: Int = 1, url: String? = "http://example.com/article", kids: [Int] = []) async throws -> Story {
        await server.story(id, url: url, kids: kids)
        return try #require(await HackerNewsClient(transport: server).story(id))
    }

    /// Tests wait as long as it takes.
    private func prepare(_ story: Story, for previews: Previews) async {
        await previews.prepare(story, for: .seconds(20))
    }

    /// - Parameter orientation: Which way up the picture is. A 6 is how phones save a picture that is higher than wide.
    private func serve(_ drawing: Drawing, at path: String, width: Int, height: Int, orientation: Int = 1) async throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        func fill(_ part: CGRect, _ red: Double, _ green: Double, _ blue: Double) {
            context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
            context.fill(part.applying(.init(scaleX: Double(width), y: Double(height))))
        }
        switch drawing {
        case .photo:
            for index in 0..<64 {
                let (column, row) = (Double(index % 8), Double(index / 8))
                fill(CGRect(x: column / 8, y: row / 8, width: 1 / 8, height: 1 / 8), column / 7, row / 7, Double(index % 3) / 2)
            }
        case .logo:
            fill(CGRect(x: 0, y: 0, width: 1, height: 1), 1, 1, 1)
            fallthrough
        case .shape:
            fill(CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2), 0, 0, 0)
        }
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, try #require(context.makeImage()), [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
        await server.answer(path, data: data as Data, headers: ["Content-Type": "image/png"])
    }

    // MARK: Words

    @Test func `The linked page is asked once, and with encryption`() async throws {
        await server.answer("/article", head)
        await server.answer("/cat.png", "", status: 404)
        let previews = previews()
        let story = try await story()
        #expect(previews.preview(of: story) == StoryPreview())

        async let first: Void = prepare(story, for: previews)
        async let second: Void = prepare(story, for: previews)
        _ = await (first, second)
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).teaser == "Words")
        #expect(await server.count("/article") == 1)
        let request = try #require(await server.requests.first { $0.url?.path() == "/article" })
        #expect(request.url?.scheme == "https")
        #expect(!request.allowsConstrainedNetworkAccess)
    }

    @Test func `Only a page that answered is not asked again`() async throws {
        let previews = previews()
        let story = try await story()
        await prepare(story, for: previews)
        #expect(previews.preview(of: story) == StoryPreview())

        await server.answer("/article", head, status: 403)
        await prepare(story, for: previews)
        await server.answer("/article", head)
        await prepare(story, for: previews)
        #expect(previews.preview(of: story) == StoryPreview(look: .words))
        #expect(await server.count("/article") == 2)
    }

    @Test(arguments: [429, 503]) func `A busy website is asked again`(status: Int) async throws {
        await server.answer("/article", head, status: status)
        let previews = previews()
        let story = try await story()
        await prepare(story, for: previews)
        #expect(previews.preview(of: story) == StoryPreview())

        await server.answer("/article", head)
        await server.answer("/cat.png", "", status: status)
        await prepare(story, for: previews)
        #expect(previews.preview(of: story) == StoryPreview(teaser: "Words"))

        try await serve(.photo, at: "/cat.png", width: 800, height: 400)
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).look == .photo)
    }

    @Test(arguments: [
        ("What do<p>you read?", "What do you read?"),
        ("Look at this.<p><pre><code>let a = 1</code></pre>Why?", "Look at this. Why?"),
        ("<pre><code>let a = 1</code></pre>", nil),
    ] as [(String, String?)])
    func `A text post speaks for itself, without its code`(text: String, teaser: String?) async throws {
        await server.answer("item/1.json", #"{"id":1,"type":"story","title":"Ask","text":"\#(text)"}"#)
        let story = try #require(await HackerNewsClient(transport: server).story(1))
        #expect(previews().preview(of: story) == StoryPreview(look: .words, teaser: teaser))
        #expect(previews().knownImage(of: story, filling: CGSize(width: 10, height: 10)) != nil)
    }

    @Test func `A quote comes from the next comment when the first one has no words`() async throws {
        await server.comment(10, text: "Thanks!")
        await server.comment(11, flag: "deleted")
        await server.comment(12, text: words)
        await server.comment(13, text: words)
        let previews = previews()
        let story = try await story(url: nil, kids: [10, 11, 12, 13])
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).quote?.text == words)
        #expect(previews.preview(of: story).quote?.author == "dang")

        let other = try await self.story(2, url: nil, kids: [10, 10, 11, 13])
        await prepare(other, for: previews)
        #expect(previews.preview(of: other).quote == nil)
    }

    @Test func `A quote disappears with its comment`() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        await server.comment(10, text: words)
        let story = try await story(url: nil, kids: [10])
        await prepare(story, for: previews(folder: folder))
        try await eventually { previews(folder: folder).preview(of: story).quote != nil }

        // Without an answer, the earlier one stays.
        let later = previews(folder: folder)
        await server.answer("item/10.json", "", status: 503)
        await prepare(story, for: later)
        #expect(later.preview(of: story).quote != nil)

        await server.comment(10, flag: "deleted")
        await prepare(story, for: later)
        #expect(later.preview(of: story).quote == nil)
    }

    @Test func `Without the permission of the reader, no page is asked`() async throws {
        await server.answer("/article", head)
        await server.comment(10, text: words)
        #expect(previews().readsLinkedPages)
        previews().readsLinkedPages = false
        let previews = previews()
        #expect(!previews.readsLinkedPages)
        let story = try await story(kids: [10])
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).teaser == nil)
        #expect(previews.preview(of: story).quote?.text == words)
        #expect(await previews.image(of: story, filling: CGSize(width: 10, height: 10)).kind == "nothing")
        #expect(await server.count("/article") == 0)
    }

    @Test func `The reader can also stop requests that already wait`() async throws {
        let previews = previews()
        var stories: [Story] = []
        for id in 1...15 {
            await server.answer("/article-\(id)", head)
            await server.hold("/article-\(id)")
            stories.append(try await story(id, url: "https://example.com/article-\(id)"))
        }
        async let end: Void = withTaskGroup { group in
            for story in stories { group.addTask { await prepare(story, for: previews) } }
        }
        func count() async -> Int { await server.requests.count { $0.url?.path().hasPrefix("/article") == true } }
        try await eventually { await count() == 10 }

        previews.readsLinkedPages = false
        for id in 1...15 { await server.release("/article-\(id)") }
        await end
        #expect(await count() == 10)
        #expect(await server.count("/cat.png") == 0)
    }

    @Test func `A story with another address has another preview`() async throws {
        let size = CGSize(width: 400, height: 200)
        await server.answer("/copy", head)
        try await serve(.photo, at: "/cat.png", width: 800, height: 400)
        await server.answer("/original", #"<meta name="description" content="Better words">"#)
        let previews = previews()
        let story = try await story(url: "https://example.com/copy")
        await prepare(story, for: previews)
        #expect(previews.preview(of: story) == StoryPreview(look: .photo, teaser: "Words"))
        #expect(await previews.image(of: story, filling: size).kind == "photo")

        let changed = try await self.story(url: "https://example.com/original")
        #expect(previews.preview(of: changed) == StoryPreview())
        await prepare(changed, for: previews)
        #expect(previews.preview(of: changed) == StoryPreview(look: .words, teaser: "Better words"))
        #expect(await previews.image(of: changed, filling: size).kind == "nothing")
    }

    // MARK: Pictures

    @Test func `A photograph can lie on its side in the file`() async throws {
        await server.answer("/article", head)
        try await serve(.photo, at: "/cat.png", width: 800, height: 400, orientation: 6)
        let previews = previews()
        let story = try await story()
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).look == .graphic)

        guard case .graphic(let picture) = await previews.image(of: story, filling: CGSize(width: 200, height: 100)) else { throw Missing() }
        #expect(picture.width == 200)
        #expect(picture.height == 400)
    }

    @Test func `A small file with a gigantic picture does not fill the memory`() async throws {
        let (width, height) = (8_000, 8_000)
        let dots = try #require(CGDataProvider(data: Data(count: width / 8 * height) as CFData))
        let picture = try #require(CGImage(
            width: width, height: height, bitsPerComponent: 1, bitsPerPixel: 1, bytesPerRow: width / 8, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: [], provider: dots, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, picture, nil)
        #expect(CGImageDestinationFinalize(file))
        #expect(data.count < 100_000)
        #expect(await PictureDecoder.look(of: data as Data) == .words)
        #expect(await PictureDecoder.picture(from: data as Data, filling: CGSize(width: 10, height: 10)) == nil)
    }

    @Test(arguments: [
        (.photo, 800, 400, .photo),
        // A large place would show only the middle of the first two, and the third would be blurry there.
        (.photo, 800, 1_000, .graphic),
        (.photo, 1_600, 400, .graphic),
        (.photo, 200, 100, .graphic),
        (.logo, 800, 400, .graphic),
    ] as [(Drawing, Int, Int, StoryLook)])
    func `Only a large photograph is a photo`(drawing: Drawing, width: Int, height: Int, look: StoryLook) async throws {
        await server.answer("/article", head)
        try await serve(drawing, at: "/cat.png", width: width, height: height)
        let previews = previews()
        let story = try await story()
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).look == look)
    }

    @Test func `The look is unknown until the picture has arrived`() async throws {
        await server.answer("/article", head)
        let previews = previews()
        let story = try await story()
        await prepare(story, for: previews)
        #expect(previews.preview(of: story) == StoryPreview(teaser: "Words"))

        try await serve(.photo, at: "/cat.png", width: 800, height: 400)
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).look == .photo)
        #expect(await server.count("/article") == 1)
    }

    @Test(arguments: [(180, .icon), (60, .words)] as [(Int, StoryLook)])
    func `Without a picture, the icon of the website is the look`(side: Int, look: StoryLook) async throws {
        await server.answer("/article", head)
        await server.answer("/cat.png", "", status: 404)
        let previews = previews()
        let story = try await story()
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).look == nil)

        try await serve(.logo, at: "/icon.png", width: side, height: side)
        await prepare(story, for: previews)
        #expect(previews.preview(of: story).look == look)
    }

    @Test func `A picture is as large as its place, and stays in memory`() async throws {
        await server.answer("/article", head)
        try await serve(.photo, at: "/cat.png", width: 2_000, height: 1_000)
        let previews = previews()
        let story = try await story()
        let size = CGSize(width: 400, height: 200)
        #expect(previews.knownImage(of: story, filling: size) == nil)

        guard case .photo(let picture) = await previews.image(of: story, filling: size) else { throw Missing() }
        #expect(picture.width == 400)
        #expect(picture.height == 200)
        #expect(previews.knownImage(of: story, filling: CGSize(width: 390, height: 195))?.kind == "photo")

        // Square places show the middle of a wide picture.
        guard case .photo(let square) = await previews.image(of: story, filling: CGSize(width: 200, height: 200)) else { throw Missing() }
        #expect(square.height == 200)
        #expect(await server.count("/cat.png") == 1)
    }

    @Test func `A picture that is far too long for its place does not fill the memory`() async throws {
        await server.answer("/article", head)
        try await serve(.logo, at: "/cat.png", width: 6_000, height: 200)
        #expect(await previews().image(of: try story(), filling: CGSize(width: 400, height: 200)).kind == "nothing")
        #expect(await previews().image(of: try story(), filling: CGSize(width: 1_000, height: 200)).kind == "graphic")
    }

    @Test func `An icon is better than a logo that is cut`() async throws {
        let size = CGSize(width: 200, height: 100)
        await server.answer("/article", head)
        try await serve(.logo, at: "/cat.png", width: 800, height: 400)
        let story = try await story()
        #expect(await previews().image(of: story, filling: size).kind == "graphic")

        try await serve(.logo, at: "/icon.png", width: 20, height: 20)
        #expect(await previews().image(of: story, filling: size).kind == "graphic")

        try await serve(.logo, at: "/icon.png", width: 180, height: 180)
        guard case .icon(let icon) = await previews().image(of: story, filling: size) else { throw Missing() }
        #expect(icon.width == 60)
    }

    @Test func `A dark icon without a background gets a white one`() async throws {
        await server.answer("/article", head)
        await server.answer("/cat.png", "", status: 404)
        try await serve(.shape, at: "/icon.png", width: 180, height: 180)
        guard case .icon(let icon) = await previews().image(of: try story(), filling: CGSize(width: 200, height: 100)) else { throw Missing() }
        #expect(try #require(PixelSample(icon)).largestArea > 0.9)
        #expect(!(try #require(PixelSample(icon)).isDarkShape))
    }

    @Test func `A picture that does not exist is asked for once until the next launch`() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        await server.answer("/article", head)
        await server.answer("/cat.png", "", status: 404)
        await server.answer("/icon.png", "", status: 404)
        let previews = previews(folder: folder)
        let story = try await story()
        for width in 1...3 {
            #expect(await previews.image(of: story, filling: CGSize(width: 200 * width, height: 100)).kind == "nothing")
        }
        #expect(await server.count("/cat.png") == 1)
        #expect(await server.count("/icon.png") == 1)

        try await serve(.photo, at: "/cat.png", width: 800, height: 400)
        try await eventually { self.previews(folder: folder).preview(of: story).teaser != nil }
        let later = self.previews(folder: folder)
        await prepare(story, for: later)
        #expect(later.preview(of: story).look == .photo)
        #expect(await server.count("/article") == 1)
    }

    @Test func `An icon that could not be found has another chance at the next launch`() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        await server.answer("/article", #"<link rel="apple-touch-icon" href="/icon.png"><meta name="description" content="Words">"#)
        await server.fail("/icon.png", .cannotFindHost)
        let story = try await story()
        let previews = previews(folder: folder)
        for _ in 1...3 { await prepare(story, for: previews) }
        #expect(previews.preview(of: story).look == .words)
        #expect(await server.count("/icon.png") == 1)

        try await serve(.logo, at: "/icon.png", width: 180, height: 180)
        try await eventually { self.previews(folder: folder).preview(of: story).teaser != nil }
        let later = self.previews(folder: folder)
        await prepare(story, for: later)
        #expect(later.preview(of: story).look == .icon)
    }

    @Test(arguments: [.cannotConnectToHost, .cannotFindHost, .secureConnectionFailed] as [URLError.Code])
    func `Without a server for its picture, a story has its icon`(code: URLError.Code) async throws {
        await server.answer("/article", head)
        await server.fail("/cat.png", code)
        try await serve(.logo, at: "/icon.png", width: 180, height: 180)
        let previews = previews()
        let story = try await story()
        for _ in 1...3 { await prepare(story, for: previews) }
        #expect(previews.preview(of: story) == StoryPreview(look: .icon, teaser: "Words"))
        #expect(await previews.image(of: story, filling: CGSize(width: 200, height: 100)).kind == "icon")
        #expect(await server.count("/cat.png") == 1)
    }

    @Test func `A picture that did not arrive is there as soon as the connection is`() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let size = CGSize(width: 200, height: 100)
        await server.answer("/article", #"<link rel="apple-touch-icon" href="/icon.png">"#)
        try await serve(.logo, at: "/icon.png", width: 180, height: 180)
        let story = try await story()
        await prepare(story, for: previews(folder: folder))
        try await eventually { previews(folder: folder).preview(of: story).look == .icon }

        // The look is there at the next launch, but the picture is not.
        let later = previews(folder: folder)
        await server.answer("/icon.png", "", status: 503)
        #expect(await later.image(of: story, filling: size).kind == "nothing")
        // In a hotel, the login page answers for every website, without the right certificate.
        await server.fail("/icon.png", .serverCertificateUntrusted)
        #expect(await later.image(of: story, filling: size).kind == "nothing")
        try await serve(.logo, at: "/icon.png", width: 180, height: 180)
        #expect(await later.image(of: story, filling: size).kind == "icon")
    }

    // MARK: The next launch

    @Test func `Everything but the pictures is there at the next launch`() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        await server.answer("/article", head)
        try await serve(.photo, at: "/cat.png", width: 800, height: 400)
        await server.comment(10, text: words)
        let story = try await story(kids: [10])
        let previews = previews(folder: folder)
        await prepare(story, for: previews)
        let preview = previews.preview(of: story)
        #expect(preview.look == .photo)
        #expect(preview.quote != nil)
        try await eventually { self.previews(folder: folder).preview(of: story) == preview }
    }

    @Test func `Only the previews that the reader has seen last stay`() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // The later the story, the longer ago somebody has seen it.
        let stories = (2...501).map { #""\#($0)":{"date":\#(-$0),"quote":{"text":"Old","author":"ada"}}"# }.joined(separator: ",")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{\(stories)}".utf8).write(to: folder.appending(path: "Previews.json"))

        await server.comment(10, text: words)
        let (new, seenAgain) = (try await story(1, url: nil, kids: [10]), try await story(501, url: nil, kids: [10]))
        let (oldest, second) = (try await story(500, url: nil), try await story(499, url: nil))
        let previews = previews(folder: folder)
        #expect(previews.preview(of: oldest).quote?.text == "Old")
        await prepare(seenAgain, for: previews)
        await prepare(new, for: previews)
        try await eventually { self.previews(folder: folder).preview(of: new).quote != nil }
        let later = self.previews(folder: folder)
        #expect(later.preview(of: seenAgain).quote != nil)
        #expect(later.preview(of: oldest).quote == nil)
        #expect(later.preview(of: second).quote != nil)
    }
}

private struct Missing: Error {}

extension StoryImage {
    fileprivate var kind: String {
        switch self {
        case .photo: "photo"
        case .graphic: "graphic"
        case .icon: "icon"
        case .nothing: "nothing"
        }
    }
}
