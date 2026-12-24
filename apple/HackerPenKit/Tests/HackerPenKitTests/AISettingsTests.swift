import Foundation
import Testing
@testable import HackerPenKit

@MainActor
struct AISettingsTests {
    private let server = FakeServer()
    private let secrets = TemporarySecretStore()
    private let defaults = UserDefaults.temporary()

    private func makeSettings() -> AISettings {
        AISettings(defaults: defaults, secrets: secrets, transport: server)
    }

    @Test func `A new reader has no model and reads Traditional Chinese`() async throws {
        let settings = makeSettings()
        #expect(settings.activeModel == nil)
        #expect(settings.language == .traditionalChinese)
        #expect(settings.display == .replaceOriginal)
        #expect(settings.keyHints == nil)
        try await settings.loadKeys()
        #expect(settings.keyHints == [:])
        #expect(settings.providersWithKey.isEmpty)
    }

    @Test func `Choices survive a restart`() async throws {
        let settings = makeSettings()
        settings.language = .japanese
        settings.display = .paragraphPairs
        settings.activate("gpt-6-luna", from: .openAI)
        try await settings.saveKey(" sk-1234567 ", for: .openAI)

        let restarted = makeSettings()
        try await restarted.loadKeys()
        #expect(restarted.language == .japanese)
        #expect(restarted.display == .paragraphPairs)
        #expect(restarted.activeModel == .init(provider: .openAI, model: "gpt-6-luna"))
        #expect(restarted.keyHints == [.openAI: "•••• 4567"])
        #expect(await secrets.secret(for: "openai") == "sk-1234567")
    }

    @Test func `Unknown stored values fall back`() {
        defaults.set("Klingon", forKey: "ai.language")
        defaults.set("sideways", forKey: "ai.translationDisplay")
        defaults.set(Data("junk".utf8), forKey: "ai.activeModel")
        let settings = makeSettings()
        #expect(settings.language == .traditionalChinese)
        #expect(settings.display == .replaceOriginal)
        #expect(settings.activeModel == nil)
    }

    @Test func `A short key is hidden completely`() async throws {
        let settings = makeSettings()
        try await settings.loadKeys()
        try await settings.saveKey("1234", for: .gemini)
        #expect(settings.keyHints == [.gemini: "••••"])
    }

    @Test func `Keys do not touch the active model`() async throws {
        let settings = makeSettings()
        try await settings.loadKeys()
        settings.activate("gpt-6-luna", from: .openAI)
        try await settings.saveKey("anthropic-key", for: .anthropic)
        try await settings.saveKey("openai-key", for: .openAI)
        #expect(settings.activeModel?.provider == .openAI)
        #expect(settings.usableModel == settings.activeModel)
        #expect(settings.providersWithKey == [.openAI, .anthropic])

        try await settings.removeKey(for: .openAI)
        #expect(settings.activeModel?.provider == .openAI)
        #expect(settings.usableModel == nil)
        #expect(settings.providersWithKey == [.anthropic])
        #expect(await secrets.secret(for: "openai") == nil)
    }

    @Test func `Choosing the same again withdraws nothing`() {
        let settings = makeSettings()
        settings.activate("gpt-6-luna", from: .openAI)
        let revision = settings.revision
        settings.activate("gpt-6-luna", from: .openAI)
        settings.language = settings.language
        settings.display = settings.display
        #expect(settings.revision == revision)

        settings.activate("gpt-5.6-luna", from: .openAI)
        #expect(settings.revision > revision)
    }

    @Test func `Models are loaded with the provider's own key`() async throws {
        await server.answer("/v1/models", #"{"data":[{"id":"gpt-4o"},{"id":"gpt-5.6-luna"}]}"#)
        let settings = makeSettings()
        await #expect(throws: AIFailure.missingKey) { try await settings.models(from: .openAI) }
        #expect(await server.requests.isEmpty)

        try await settings.saveKey("openai-key", for: .openAI)
        #expect(try await settings.models(from: .openAI) == ["gpt-5.6-luna"])
        #expect(await server.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer openai-key")
    }

    @Test func `A request needs a key first and a model next`() async throws {
        let settings = makeSettings()
        await #expect(throws: AIFailure.missingKey) { try await settings.setup() }
        try await settings.saveKey("anthropic-key", for: .anthropic)
        await #expect(throws: AIFailure.missingModel) { try await settings.setup() }
        settings.activate("claude-haiku-5-5", from: .anthropic)
        #expect(try await settings.setup().key == "anthropic-key")
        try await settings.removeKey(for: .anthropic)
        await #expect(throws: AIFailure.missingKey) { try await settings.setup() }
    }
}

extension UserDefaults {
    /// Settings that no other test sees.
    static func temporary() -> UserDefaults {
        // A name that is a path keeps the file out of the user's own preferences.
        UserDefaults(suiteName: FileManager.default.temporaryDirectory.path() + UUID().uuidString)!
    }
}
