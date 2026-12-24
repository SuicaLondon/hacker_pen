/// Why a summary, a translation or a model list could not be made.
public enum AIFailure: Error, Hashable, Sendable {
    // Settings
    case missingKey
    case missingModel
    case keyRejected

    // The page to summarize
    case pageUnavailable
    case pageHasNoText

    // The provider
    case connection(RequestFailure)
    case modelListUnavailable
    /// The provider's own explanation, in English.
    case provider(message: String)
    case declined
    case answerCutOff
    case noAnswer
    case unknown

    init(_ error: any Error) {
        self = error as? AIFailure ?? .connection(RequestFailure(error))
    }

    /// Whether the reader has to change something in Settings before trying again.
    public var needsSettings: Bool {
        switch self {
        case .missingKey, .missingModel, .keyRejected: true
        default: false
        }
    }
}
