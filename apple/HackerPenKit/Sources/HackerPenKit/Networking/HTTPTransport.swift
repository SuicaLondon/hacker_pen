public import Foundation

/// Every request of the app goes through this, so that tests and fixtures can answer instead of a server. Only the web page
/// of an article does not.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Downloads a web page, which may be without encryption, unlike everything else. The answer is empty for a file
    /// without text, such as a PDF or a video, because it could be large.
    func page(for request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Downloads a web page only up to the end of its head. The answer is empty for anything else.
    func head(for request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Downloads a picture, or takes it from the disk when it was there before. The answer is empty for anything else, and for a
    /// picture that is too large.
    func picture(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension HTTPTransport {
    public func page(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await send(request)
    }

    public func head(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await send(request)
    }

    public func picture(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await send(request)
    }
}

extension HTTPURLResponse {
    var isSuccess: Bool { 200..<300 ~= statusCode }

    /// Whether the same request can have another answer in a few minutes. Many websites are busy when they are on Hacker News.
    var isTemporary: Bool { statusCode == 408 || statusCode == 429 || statusCode >= 500 }

    var isText: Bool { isMarkup || mimeType?.lowercased().hasPrefix("text/") == true }

    /// Whether the text has tags. The types of Office files contain "xml" too, but not at the end.
    var isMarkup: Bool {
        guard let type = mimeType?.lowercased() else { return true }
        return type.contains("html") || type.hasSuffix("xml")
    }

    /// Some servers do not say what kind of file it is.
    fileprivate var canBePicture: Bool {
        guard let type = mimeType?.lowercased() else { return true }
        return type.hasPrefix("image/") || type.hasSuffix("octet-stream")
    }
}

extension URLError {
    /// Whether there is no server at an address, or none with encryption, so that asking again does not help. Some pages name a
    /// picture that is only on the computer of their author.
    var hasNoServer: Bool {
        switch code {
        case .cannotFindHost, .cannotConnectToHost, .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
            .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
            true
        default:
            false
        }
    }
}

/// Sends requests with `URLSession`. Only pictures stay on disk.
public struct URLSessionTransport: HTTPTransport {
    /// Far more than the text that a model gets to read.
    private static let maximumPageSize = 5_000_000
    /// Some pages have large scripts in their head, before the part that is about the page.
    private static let maximumHeadSize = 600_000
    private static let maximumPictureSize = 20_000_000

    private let session: URLSession
    private let pictureSession: URLSession

    /// - Parameter pictureFolder: Where pictures stay for the next launch. `nil` forgets them.
    public init(pictureFolder: URL? = nil) {
        let configuration = URLSessionConfiguration.ephemeral
        // Otherwise, a website would know which of its previews and pictures belong to the same reader.
        configuration.httpCookieStorage = nil
        // Some pages never end. By itself, the session would read them for seven days.
        configuration.timeoutIntervalForResource = 300
        session = URLSession(configuration: configuration)

        if let pictureFolder {
            configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 200_000_000, directory: pictureFolder)
            configuration.requestCachePolicy = .returnCacheDataElseLoad
        }
        configuration.timeoutIntervalForResource = 60
        pictureSession = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request, delegate: TaskDelegate())
        return (data, try response.http)
    }

    @concurrent
    public func page(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (bytes, response) = try await session.bytes(for: request, delegate: TaskDelegate())
            defer { bytes.task.cancel() }
            guard try response.http.isText else { return (Data(), try response.http) }
            return (Data(try await bytes.first(Self.maximumPageSize)), try response.http)
        } catch let error as URLError where error.code == .appTransportSecurityRequiresSecureConnection {
            return try await InsecurePage.load(request)
        }
    }

    @concurrent
    public func picture(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (bytes, response) = try await pictureSession.bytes(for: request, delegate: TaskDelegate())
        defer { bytes.task.cancel() }
        let http = try response.http
        guard http.canBePicture, response.expectedContentLength <= Self.maximumPictureSize else { return (Data(), http) }
        // The end of a file with an unknown size is not worth more than its first bytes.
        let picture = try await bytes.first(Self.maximumPictureSize + 1)
        return (picture.count > Self.maximumPictureSize ? Data() : Data(picture), http)
    }

    @concurrent
    public func head(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (bytes, answer) = try await session.bytes(for: request, delegate: TaskDelegate())
        defer { bytes.task.cancel() }
        let response = try answer.http
        guard response.isMarkup else { return (Data(), response) }

        var head = Data()
        // Both tags are optional, but a page has at least one of them.
        let ends = [Data("</head".utf8), Data("<body".utf8)]
        for try await byte in bytes.prefix(Self.maximumHeadSize) {
            head.append(byte)
            let isLastLetter = byte == UInt8(ascii: "d") || byte == UInt8(ascii: "y")
            if isLastLetter, ends.contains(where: head.hasSuffix) { break }
        }
        return (head, response)
    }
}

extension Data {
    fileprivate func hasSuffix(_ end: Data) -> Bool { suffix(end.count) == end }
}

extension URLSession.AsyncBytes {
    fileprivate func first(_ count: Int) async throws -> [UInt8] {
        try await prefix(count).reduce(into: []) { $0.append($1) }
    }
}

extension URLResponse {
    fileprivate var http: HTTPURLResponse {
        get throws {
            guard let response = self as? HTTPURLResponse else { throw RequestFailure.unexpectedResponse }
            return response
        }
    }
}

private final class TaskDelegate: NSObject, URLSessionDataDelegate {
    /// By itself, the session would also keep the answer that a picture does not exist, and never ask again.
    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        willCacheResponse answer: CachedURLResponse,
        completionHandler: @escaping @Sendable (CachedURLResponse?) -> Void
    ) {
        completionHandler((answer.response as? HTTPURLResponse)?.isSuccess == true ? answer : nil)
    }

    /// Keeps API keys with the provider. By itself, the session passes most headers on to whatever host an answer names.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let staysOnHost = request.url?.host() == task.originalRequest?.url?.host()
        let plainRequest = request.url.map { URLRequest(url: $0, timeoutInterval: request.timeoutInterval) }
        completionHandler(staysOnHost ? request : plainRequest)
    }
}
