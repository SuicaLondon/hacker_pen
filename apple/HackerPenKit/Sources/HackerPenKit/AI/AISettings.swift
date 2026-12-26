import Foundation
public import Observation

/// The reader's choices for summaries and translations. Changes are saved at once.
@MainActor
@Observable
public final class AISettings {
    public struct ActiveModel: Hashable, Codable, Sendable {
        public let provider: AIProvider
        public let model: String
    }

    private enum StorageKey {
        static let activeModel = "ai.activeModel"
        static let language = "ai.language"
        static let display = "ai.translationDisplay"
    }

    public private(set) var activeModel: ActiveModel? {
        didSet { if activeModel != oldValue { save(try? JSONEncoder().encode(activeModel), for: StorageKey.activeModel) } }
    }

    public var language: TargetLanguage {
        didSet { if language != oldValue { save(language.rawValue, for: StorageKey.language) } }
    }

    public var display: TranslationDisplay {
        didSet { if display != oldValue { save(display.rawValue, for: StorageKey.display) } }
    }

    /// The end of every saved key, to tell keys apart without showing them. `nil` until `loadKeys()` has finished.
    public private(set) var keyHints: [AIProvider: String]?

    /// Changes together with the settings. An answer made at another revision no longer counts.
    private(set) var revision = 0

    private let defaults: UserDefaults
    private let secrets: any SecretStore
    private let client: AIClient

    init(defaults: UserDefaults, secrets: any SecretStore, transport: any HTTPTransport) {
        self.defaults = defaults
        self.secrets = secrets
        client = AIClient(transport: transport)

        activeModel = defaults.data(forKey: StorageKey.activeModel)
            .flatMap { try? JSONDecoder().decode(ActiveModel.self, from: $0) }
        language = defaults.string(forKey: StorageKey.language).flatMap(TargetLanguage.init) ?? .traditionalChinese
        display = defaults.string(forKey: StorageKey.display).flatMap(TranslationDisplay.init) ?? .replaceOriginal
    }

    /// The active model, as long as its provider has a key.
    public var usableModel: ActiveModel? {
        activeModel.flatMap { keyHints?[$0.provider] == nil ? nil : $0 }
    }

    /// The providers that can be used now, because they have a key.
    public var providersWithKey: [AIProvider] {
        AIProvider.allCases.filter { keyHints?[$0] != nil }
    }

    public func loadKeys() async throws {
        var hints: [AIProvider: String] = [:]
        for provider in AIProvider.allCases {
            hints[provider] = try await key(for: provider).map(Self.hint)
        }
        keyHints = hints
    }

    /// Saving a key does not change which model is active.
    public func saveKey(_ key: String, for provider: AIProvider) async throws {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        try await secrets.setSecret(key, for: provider.rawValue)
        keyHints?[provider] = Self.hint(key)
        revision += 1
    }

    public func removeKey(for provider: AIProvider) async throws {
        try await secrets.removeSecret(for: provider.rawValue)
        keyHints?[provider] = nil
        revision += 1
    }

    /// The models to choose from. Empty when the key can use none of the recommended models.
    public func models(from provider: AIProvider) async throws(AIFailure) -> [String] {
        let key = try await requiredKey(for: provider)
        return ModelCatalog.recommended(for: provider, from: try await client.models(from: provider, key: key))
    }

    public func activate(_ model: String, from provider: AIProvider) {
        activeModel = ActiveModel(provider: provider, model: model)
    }

    /// Everything a request needs, or the reason why it cannot be made yet.
    func setup() async throws(AIFailure) -> AISetup {
        guard let activeModel else { throw await hasKey() ? .missingModel : .missingKey }
        let key = try await requiredKey(for: activeModel.provider)
        return AISetup(
            provider: activeModel.provider,
            model: activeModel.model,
            key: key,
            language: language,
            display: display
        )
    }

    /// What the reader has to add before a model can answer. `nil` when nothing is missing.
    func missingSetup() async -> AIFailure? {
        do {
            _ = try await setup()
            return nil
        } catch {
            return error
        }
    }

    private func requiredKey(for provider: AIProvider) async throws(AIFailure) -> String {
        guard let key = try? await key(for: provider) else { throw .missingKey }
        return key
    }

    private func hasKey() async -> Bool {
        for provider in AIProvider.allCases where (try? await key(for: provider)) != nil {
            return true
        }
        return false
    }

    private func key(for provider: AIProvider) async throws -> String? {
        let key = try await secrets.secret(for: provider.rawValue)
        return key?.isEmpty == false ? key : nil
    }

    private func save(_ value: Any?, for key: String) {
        defaults.set(value, forKey: key)
        revision += 1
    }

    private static func hint(_ key: String) -> String {
        key.count > 4 ? "•••• \(key.suffix(4))" : "••••"
    }
}
