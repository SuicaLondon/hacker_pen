public import Foundation

/// The seam between the app and the network. Tests and UI-test fixtures provide their own.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// Sends requests with `URLSession` and keeps nothing on disk, because the app has no offline mode.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init() {
        session = URLSession(configuration: .ephemeral)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw RequestFailure.unexpectedResponse
        }
        return (data, response)
    }
}
