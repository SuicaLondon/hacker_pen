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

    @Test(arguments: ["<title>A</title></head", "<title>A</title><body"])
    func `Of a preview, only the head of the page arrives`(end: String) async throws {
        let server = try await LocalServer([
            "/page": .init(headers: ["Content-Type": "text/html"], body: Data("\(end)>Much more".utf8), isUnfinished: true),
            "/file": .init(headers: ["Content-Type": "application/pdf"], body: Data(count: 1_000), isUnfinished: true),
        ])
        let (head, _) = try await transport.head(for: URLRequest(url: server.url("/page")))
        #expect(String(decoding: head, as: UTF8.self) == end)
        #expect(try await transport.head(for: URLRequest(url: server.url("/file"))).0.isEmpty)
    }

    @Test func `A website cannot connect the previews of a reader`() async throws {
        let server = try await LocalServer([
            "/page": .init(headers: ["Content-Type": "text/html", "Set-Cookie": "id=42"], body: Data("<body".utf8)),
            "/cat.png": .init(headers: ["Content-Type": "image/png", "Set-Cookie": "id=42"], body: Data(count: 10)),
        ])
        for _ in 1...2 {
            _ = try await transport.head(for: URLRequest(url: server.url("/page")))
            _ = try await transport.picture(for: URLRequest(url: server.url("/cat.png")))
        }
        #expect(server.requests.count == 4)
        #expect(!server.requests.contains { $0.contains("id=42") })
    }

    @Test func `Only a picture of a reasonable size arrives`() async throws {
        let server = try await LocalServer([
            "/film": .init(headers: ["Content-Type": "video/mp4"], body: Data(count: 1_000), isUnfinished: true),
            "/large": .init(headers: ["Content-Type": "image/png"], body: Data(count: 20_000_001), isUnfinished: true),
            "/endless": .init(headers: ["Content-Type": "image/png"], body: Data(count: 20_000_001), hasSize: false),
            "/unknown": .init(headers: ["Content-Type": "binary/octet-stream"], body: Data(count: 1_000)),
        ])
        #expect(try await transport.picture(for: URLRequest(url: server.url("/film"))).0.isEmpty)
        #expect(try await transport.picture(for: URLRequest(url: server.url("/large"))).0.isEmpty)
        #expect(try await transport.picture(for: URLRequest(url: server.url("/endless"))).0.isEmpty)
        #expect(try await transport.picture(for: URLRequest(url: server.url("/unknown"))).0.count == 1_000)
    }

    @Test func `A picture that did not exist is asked for again`() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let page = LocalServer.Answer(status: "404 Not Found", headers: ["Content-Type": "image/png"], body: Data(count: 100))
        let server = try await LocalServer(["/cat.png": page])
        let request = try URLRequest(url: server.url("/cat.png"))
        let transport = URLSessionTransport(pictureFolder: folder)
        for count in 1...3 {
            #expect(try await transport.picture(for: request).1.statusCode == 404)
            #expect(server.requests.count == count)
            // An answer that stays would be on the disk a little later.
            try await Task.sleep(for: .milliseconds(300))
        }
    }

    @Test func `A picture comes from the disk the second time`() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try await LocalServer(["/cat.png": .init(headers: ["Content-Type": "image/png"], body: Data(count: 5_000))])
        let request = try URLRequest(url: server.url("/cat.png"))
        let transport = URLSessionTransport(pictureFolder: folder)
        _ = try await transport.picture(for: request)
        // The disk is written a little later.
        try await eventually {
            let count = server.requests.count
            let picture = try? await transport.picture(for: request)
            return picture?.0.count == 5_000 && server.requests.count == count
        }
    }
}
