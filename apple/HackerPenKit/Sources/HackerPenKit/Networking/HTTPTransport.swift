public import Foundation

/// Every request of the app goes through this, so that tests and fixtures can answer instead of a server. Only the web page
/// of an article does not.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Downloads a web page, which may be without encryption, unlike everything else. The answer is empty for a file
    /// without text, such as a PDF or a video, because it could be large.
    func page(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension HTTPTransport {
    public func page(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await send(request)
    }
}

extension HTTPURLResponse {
    var isText: Bool { isMarkup || mimeType?.lowercased().hasPrefix("text/") == true }

    /// Whether the text has tags. The types of Office files contain "xml" too, but not at the end.
    var isMarkup: Bool {
        guard let type = mimeType?.lowercased() else { return true }
        return type.contains("html") || type.hasSuffix("xml")
    }
}

/// Sends requests with `URLSession` and keeps nothing on disk, because the app has no offline mode.
public struct URLSessionTransport: HTTPTransport {
    /// Far more than the text that a model gets to read.
    private static let maximumPageSize = 5_000_000

    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        // Some pages never end. By itself, the session would read them for seven days.
        configuration.timeoutIntervalForResource = 300
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request, delegate: RedirectGuard())
        guard let response = response as? HTTPURLResponse else {
            throw RequestFailure.unexpectedResponse
        }
        return (data, response)
    }

    public func page(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (bytes, response) = try await session.bytes(for: request, delegate: RedirectGuard())
            guard let response = response as? HTTPURLResponse else {
                throw RequestFailure.unexpectedResponse
            }
            guard response.isText else {
                bytes.task.cancel()
                return (Data(), response)
            }
            return (try await bytes.prefix(Self.maximumPageSize).reduce(into: Data()) { $0.append($1) }, response)
        } catch let error as URLError where error.code == .appTransportSecurityRequiresSecureConnection {
            return try await InsecurePage.load(request)
        }
    }
}

/// Keeps API keys with the provider. By itself, `URLSession` passes most headers on to whatever host an answer names.
private final class RedirectGuard: NSObject, URLSessionTaskDelegate {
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
