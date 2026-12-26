#if DEBUG
import Foundation
import HackerPenKit
import Synchronization

/// Answers from memory, so that UI tests see the same stories each time and never use a real API key. Only the web pages of
/// articles still come from their servers.
final class FixtureTransport: HTTPTransport {
    /// Starts the app with fixtures: `HackerPen -fixtures`.
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-fixtures") }

    /// The new stories can be loaded once, and then every refresh fails.
    private let hasNewStories = Mutex(true)

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else { throw URLError(.badURL) }
        let answer = switch url.host() {
        case "hacker-news.firebaseio.com": hackerNews(url.lastPathComponent)
        case "api.openai.com": openAI(url.lastPathComponent, body: request.httpBody)
        default: Self.page
        }
        guard let answer else { throw URLError(.notConnectedToInternet) }
        let headers = ["Content-Type": answer.hasPrefix("<") ? "text/html; charset=utf-8" : "application/json"]
        return (Data(answer.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!)
    }

    // MARK: - Hacker News

    private func hackerNews(_ file: String) -> String? {
        switch file {
        case "topstories.json": Self.list(1...45)
        case "newstories.json": hasNewStories.withLock { isNew in
                defer { isNew = false }
                return isNew ? Self.list(101...130) : nil
            }
        case "beststories.json": "[]"
        case "askstories.json": Self.list(2...2)
        case "showstories.json": nil
        case "ada.json":
            Self.json([
                "id": "ada", "created": 1_160_418_092, "karma": 4_321, "submitted": Array(1...12),
                "about": "Writes about <i>analytical engines</i>.",
            ])
        default:
            Int(file.dropLast(".json".count)).map(item)
        }
    }

    private func item(_ id: Int) -> String {
        switch id {
        case 1:
            Self.story(id, "Show how a compiler works", url: "https://example.com/compiler", comments: 4, kids: [1_001, 1_002])
        case 2:
            Self.story(id, "Ask HN: What are you reading?", text: Self.longText, comments: 0)
        case 3:
            Self.story(id, "A page that cannot be reached", url: "https://unreachable.invalid/", comments: 0)
        case 5:
            Self.story(id, "A long discussion", url: "https://example.com/5", comments: 60, kids: Array(5_001...5_060))
        case 5_001...5_060:
            Self.comment(id, by: "alan", "Comment \(id - 5_000)." + String(repeating: " It has a few words.", count: id % 9))
        case 1_001:
            Self.comment(id, by: "ada", "See <a href=\"https://example.com/notes\">my notes</a>.<p>They are short.", kids: [1_003])
        case 1_002:
            Self.comment(id, by: "grace", "Try this:<p><pre><code>let answer = 42\n</code></pre>")
        case 1_003:
            Self.comment(id, by: "alan", "Thank you!", kids: [1_004])
        case 1_004:
            Self.comment(id, by: "ada", "You are welcome.")
        default:
            Self.story(id, "Story number \(id)", url: "https://example.com/\(id)", comments: 0)
        }
    }

    /// Needs scrolling on every screen.
    private static let longText = "Something about <i>compilers</i>." + (1...40).map { number in
        "<p>\(number). I like books that explain one thing well and leave the rest to the reader."
    }.joined()

    private static func list(_ ids: ClosedRange<Int>) -> String {
        json(Array(ids))
    }

    private static func story(
        _ id: Int, _ title: String, url: String? = nil, text: String? = nil, comments: Int, kids: [Int] = []
    ) -> String {
        var story: [String: Any] = [
            "id": id, "type": "story", "by": "ada", "time": twoHoursAgo, "title": title, "score": 100 + id,
            "descendants": comments, "kids": kids,
        ]
        story["url"] = url
        story["text"] = text
        return json(story)
    }

    private static func comment(_ id: Int, by author: String, _ text: String, kids: [Int] = []) -> String {
        json(["id": id, "type": "comment", "by": author, "time": twoHoursAgo, "text": text, "kids": kids])
    }

    private static var twoHoursAgo: Int { Int(Date.now.timeIntervalSince1970) - 2 * 60 * 60 }

    // MARK: - AI

    private func openAI(_ endpoint: String, body: Data?) -> String? {
        switch endpoint {
        case "models":
            Self.json(["data": [["id": "gpt-6-luna"], ["id": "gpt-5.6-luna"]]])
        case "completions":
            Self.completion(for: body.map { String(decoding: $0, as: UTF8.self) } ?? "")
        default:
            nil
        }
    }

    private static func completion(for request: String) -> String {
        let answer = request.contains("Summarize")
            ? "- **Parsing** comes first\n- Code generation comes last\n\n**Takeaway:** it is simpler than it looks."
            : "Translated comment."
        return json(["choices": [["message": ["content": answer], "finish_reason": "stop"]]])
    }

    private static let page = """
        <html>
        <head><meta name="description" content="About a program that writes programs."></head>
        <body><p>A compiler reads code and writes other code.</p></body>
        </html>
        """

    private static func json(_ value: Any) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: value), as: UTF8.self)
    }
}

extension Services {
    /// Fixtures without a saved key or settings. New ones are forgotten when the app quits.
    static func fixtures() -> Services {
        let defaults = UserDefaults(suiteName: "dev.suica.hackerPen.fixtures")!
        defaults.removePersistentDomain(forName: "dev.suica.hackerPen.fixtures")
        return Services(
            transport: FixtureTransport(),
            secrets: TemporarySecretStore(),
            defaults: defaults,
            storyFolder: nil
        )
    }
}
#endif
