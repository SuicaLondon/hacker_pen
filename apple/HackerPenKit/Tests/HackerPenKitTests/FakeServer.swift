import Foundation
@testable import HackerPenKit

/// Answers requests from memory. Tests can fail them, hold them back, and see what was asked.
actor FakeServer: HTTPTransport {
    struct Answer: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body: Data
    }

    private var answers: [String: Answer] = [:]
    private var held: Set<String> = []
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
    private(set) var requests: [URLRequest] = []

    /// The paths that were asked for, such as `item/1.json`.
    var paths: [String] {
        requests.compactMap { $0.url.map(Self.path) }
    }

    func count(_ path: String) -> Int {
        paths.count { $0 == path }
    }

    func answer(_ path: String, _ body: String, status: Int = 200, headers: [String: String] = [:]) {
        answers[path] = Answer(status: status, headers: headers, body: Data(body.utf8))
    }

    func answer(_ path: String, data: Data, headers: [String: String]) {
        answers[path] = Answer(headers: headers, body: data)
    }

    /// Makes requests for `path` wait until `release` is called.
    func hold(_ path: String) {
        held.insert(path)
    }

    func release(_ path: String) {
        held.remove(path)
        waiting.removeValue(forKey: path)?.forEach { $0.resume() }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let url = request.url!
        let path = Self.path(url)
        // The answer belongs to the moment of the request, even when it arrives later.
        let answer = answers[path]
        if held.contains(path) {
            await withCheckedContinuation { waiting[path, default: []].append($0) }
        }
        guard let answer else { throw URLError(.notConnectedToInternet) }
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

/// Waits until `condition` holds. A test that waits for something that never happens fails at its time limit.
@MainActor
func eventually(_ condition: () async -> Bool) async throws {
    while await !condition() {
        try await Task.sleep(for: .milliseconds(1))
    }
}
