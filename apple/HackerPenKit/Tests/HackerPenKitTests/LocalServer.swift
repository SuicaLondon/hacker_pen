import Foundation
import Network
import Synchronization
import Testing

/// Answers requests over plain HTTP, and only to this device. Stops when nobody needs it anymore.
final class LocalServer: Sendable {
    struct Answer {
        var status = "200 OK"
        var headers: [String: String] = [:]
        var body = Data()
        /// Whether something is still missing after the body. The connection stays open until `disconnect()`.
        var isUnfinished = false
        /// Without this, the body ends with the connection.
        var hasSize = true

        fileprivate var data: Data {
            var lines = ["HTTP/1.1 \(status)", "Connection: close"]
            if hasSize { lines.append("Content-Length: \(body.count + (isUnfinished ? 1 : 0))") }
            lines += headers.map { "\($0): \($1)" }
            return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8) + body
        }
    }

    private let answers: [String: Answer]
    private let listener: NWListener
    private let log = Mutex<[String]>([])
    private let unfinished = Mutex<[NWConnection]>([])

    /// The requests as they arrived.
    var requests: [String] { log.withLock(\.self) }

    /// - Parameter answers: The answers by path. Any other path does not exist.
    init(_ answers: [String: Answer]) async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        self.answers = answers
        listener = try NWListener(using: parameters)

        let states = AsyncStream { continuation in
            listener.stateUpdateHandler = { continuation.yield($0) }
        }
        listener.newConnectionHandler = { [weak self] in self?.answer($0) }
        listener.start(queue: .global())
        for await state in states {
            if case .ready = state { break }
            if case .failed(let error) = state { throw error }
        }
    }

    deinit {
        listener.cancel()
        disconnect()
    }

    /// Breaks the connections with unfinished answers.
    func disconnect() {
        unfinished.withLock { connections in
            connections.forEach { $0.cancel() }
            connections = []
        }
    }

    /// - Parameter host: The server answers to the name of this device too.
    func url(_ path: String, host: String = "127.0.0.1") throws -> URL {
        let port = try #require(listener.port)
        return try #require(URL(string: "http://\(host):\(port)\(path)"))
    }

    private func answer(_ connection: NWConnection) {
        connection.start(queue: .global())
        connection.receive(minimumIncompleteLength: 1, maximumLength: 10_000) { [answers, weak self] data, _, _, _ in
            let request = String(decoding: data ?? Data(), as: UTF8.self)
            self?.log.withLock { $0.append(request) }
            let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            let answer = answers[path] ?? Answer(status: "404 Not Found")
            if answer.isUnfinished {
                self?.unfinished.withLock { $0.append(connection) }
                return connection.send(content: answer.data, completion: .idempotent)
            }
            connection.send(content: answer.data, contentContext: .finalMessage, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }
}
