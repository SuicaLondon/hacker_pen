import Foundation

/// Why a request did not produce something the app can show.
public enum RequestFailure: Error, Hashable, Sendable {
    case offline
    case timedOut
    case status(Int)
    case unexpectedResponse
    case connectionFailed

    public init(_ error: any Error) {
        switch error {
        case let failure as RequestFailure:
            self = failure
        case is DecodingError:
            self = .unexpectedResponse
        case let error as URLError:
            switch error.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
                self = .offline
            case .timedOut:
                self = .timedOut
            default:
                self = .connectionFailed
            }
        default:
            self = .connectionFailed
        }
    }
}
