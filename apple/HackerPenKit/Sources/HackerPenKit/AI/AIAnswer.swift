public import Observation

/// One answer from a model, from the request to the result.
///
/// Changing the AI settings withdraws the answer, because it was made for other settings.
@MainActor
@Observable
public final class AIAnswer {
    public enum State: Hashable, Sendable {
        case notRequested
        case loading
        case ready(String)
        case failed(AIFailure)
    }

    private var latest = State.notRequested
    private var revision = 0
    private let settings: AISettings
    private let request: @Sendable (AISetup) async throws -> String

    init(settings: AISettings, request: @escaping @Sendable (AISetup) async throws -> String) {
        self.settings = settings
        self.request = request
    }

    public var state: State {
        revision == settings.revision ? latest : .notRequested
    }

    /// Lets the next request happen as if there had been none before.
    func forgetFailure() {
        if case .failed = latest { latest = .notRequested }
    }

    /// Asks the model, unless it is already answering.
    func generate() async {
        guard state != .loading else { return }
        let revision = settings.revision
        self.revision = revision
        latest = .loading

        let result: State
        do {
            result = .ready(try await request(settings.setup()))
        } catch {
            result = .failed(AIFailure(error))
        }
        // With other settings, a newer request may have replaced this one.
        guard self.revision == revision else { return }
        latest = result
    }
}
