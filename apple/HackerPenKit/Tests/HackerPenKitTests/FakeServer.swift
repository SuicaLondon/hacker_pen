import Foundation
import Testing
@testable import HackerPenKit

/// Answers requests from memory. Tests can fail them, hold them back, and see what was asked.
actor FakeServer: HTTPTransport {
    struct Answer: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body: Data
    }

    private var answers: [String: Answer] = [:]
    private var failures: [String: URLError.Code] = [:]
    /// The paths whose answers wait, with a limit, so that a test that fails before `release` still ends.
    private var held: [String: ContinuousClock.Instant] = [:]
    private(set) var requests: [URLRequest] = []

    /// How often a path such as `item/1.json` was asked for.
    func count(_ path: String) -> Int {
        requests.count { $0.url.map(Self.path) == path }
    }

    func answer(_ path: String, _ body: String, status: Int = 200, headers: [String: String] = [:]) {
        answers[path] = Answer(status: status, headers: headers, body: Data(body.utf8))
    }

    func answer(_ path: String, data: Data, headers: [String: String]) {
        answers[path] = Answer(headers: headers, body: data)
    }

    /// Lets requests for `path` end without an answer. Without this, a path that nobody has set looks like a missing connection.
    func fail(_ path: String, _ code: URLError.Code) {
        answers[path] = nil
        failures[path] = code
    }

    /// Makes requests for `path` wait until `release` is called.
    func hold(_ path: String) {
        held[path] = .now + .seconds(20)
    }

    func release(_ path: String) {
        held[path] = nil
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let url = request.url!
        let path = Self.path(url)
        // The answer belongs to the moment of the request, even when it arrives later.
        let answer = answers[path]
        while let limit = held[path], .now < limit { try await Task.sleep(for: .milliseconds(1)) }
        guard let answer else { throw URLError(failures[path] ?? .notConnectedToInternet) }
        let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: answer.headers)!
        return (answer.body, response)
    }

    private static func path(_ url: URL) -> String {
        let path = url.path()
        return path.split(separator: "/v0/", maxSplits: 1).last.map(String.init) ?? path
    }
}

// MARK: - Hacker News

extension FakeServer {
    func story(
        _ id: Int,
        title: String = "A story",
        url: String? = "https://example.com/article",
        kids: [Int] = [],
        type: String = "story"
    ) {
        let url = url.map { #","url":"\#($0)""# } ?? ""
        answer("item/\(id).json", """
            {"id":\(id),"type":"\(type)","by":"pg","time":1,"title":"\(title)","score":5,"descendants":\(kids.count),"kids":\(kids)\(url)}
            """)
    }

    func comment(_ id: Int, text: String = "Hello", kids: [Int] = [], flag: String? = nil) {
        let flag = flag.map { #","\#($0)":true"# } ?? ""
        answer("item/\(id).json", """
            {"id":\(id),"type":"comment","by":"dang","time":1,"text":"\(text)","kids":\(kids)\(flag)}
            """)
    }

    func feed(_ feed: Feed, _ ids: [Int]) {
        answer(feed.path, "\(ids)")
    }
}

/// Waits until `condition` holds. The test fails when that takes too long.
func eventually(_ condition: () async -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    // At least 20 seconds. When something else blocks the main actor, no time limit would be long enough.
    for _ in 1...20_000 {
        if await condition() { return }
        try await Task.sleep(for: .milliseconds(1))
    }
    try #require(await condition(), "This took too long.", sourceLocation: sourceLocation)
}
