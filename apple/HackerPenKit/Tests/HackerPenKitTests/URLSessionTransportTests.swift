import Foundation
import Testing
@testable import HackerPenKit

@Suite(.timeLimit(.minutes(1)))
struct URLSessionTransportTests {
    private let transport = URLSessionTransport()

    @Test(arguments: ["302 Found", "307 Temporary Redirect"])
    func `A key does not follow the answer to another host`(status: String) async throws {
        let other = try await LocalServer(["/other": .init(body: Data("Hello".utf8))])
        let provider = try await LocalServer([
            "/start": .init(status: status, headers: ["Location": try other.url("/other", host: "localhost").absoluteString]),
        ])
        let request = try URLRequest(provider.url("/start"), headers: ["x-api-key": "secret"], json: ["prompt": "private"])

        let (data, _) = try await transport.send(request)
        #expect(String(decoding: data, as: UTF8.self) == "Hello")
        #expect(provider.requests.first?.contains("secret") == true)
        let received = try #require(other.requests.first)
        #expect(!received.contains("secret"))
        #expect(!received.contains("private"))
    }

    @Test func `A key stays with a provider that moved a page`() async throws {
        let provider = try await LocalServer([
            "/start": .init(status: "308 Permanent Redirect", headers: ["Location": "/moved"]),
            "/moved": .init(body: Data("Hello".utf8)),
        ])
        _ = try await transport.send(URLRequest(provider.url("/start"), headers: ["x-api-key": "secret"]))
        #expect(provider.requests.last?.hasPrefix("GET /moved") == true)
        #expect(provider.requests.last?.contains("secret") == true)
    }

    @Test func `A web page arrives completely, and a file without text not at all`() async throws {
        let server = try await LocalServer([
            "/page": .init(headers: ["Content-Type": "text/html"], body: Data("<p>Hello".utf8)),
            "/file": .init(headers: ["Content-Type": "video/mp4"], body: Data(count: 1_000)),
        ])
        let (page, _) = try await transport.page(for: URLRequest(url: server.url("/page")))
        #expect(String(decoding: page, as: UTF8.self) == "<p>Hello")

        let (file, response) = try await transport.page(for: URLRequest(url: server.url("/file")))
        #expect(file.isEmpty)
        #expect(response.mimeType == "video/mp4")
    }
}
