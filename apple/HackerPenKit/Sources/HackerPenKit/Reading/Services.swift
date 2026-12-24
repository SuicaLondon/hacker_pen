public import Foundation

/// What all windows of the app share.
@MainActor
public final class Services {
    public let hackerNews: HackerNewsClient
    public let settings: AISettings
    let assistant: AIAssistant

    public init(transport: any HTTPTransport, secrets: any SecretStore, defaults: UserDefaults) {
        hackerNews = HackerNewsClient(transport: transport)
        settings = AISettings(defaults: defaults, secrets: secrets, transport: transport)
        assistant = AIAssistant(transport: transport)
    }
}
