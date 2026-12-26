public import Foundation

/// What all windows of the app share.
@MainActor
public final class Services {
    let hackerNews: HackerNewsClient
    let archive: StoryArchive
    public let previews: Previews
    public let settings: AISettings
    let assistant: AIAssistant

    /// - Parameter storyFolder: Where the stories of the last launch and their previews are. `nil` forgets them.
    public init(transport: any HTTPTransport, secrets: any SecretStore, defaults: UserDefaults, storyFolder: URL?) {
        hackerNews = HackerNewsClient(transport: transport)
        archive = StoryArchive(folder: storyFolder)
        previews = Previews(client: hackerNews, transport: transport, defaults: defaults, folder: storyFolder)
        settings = AISettings(defaults: defaults, secrets: secrets, transport: transport)
        assistant = AIAssistant(transport: transport)
    }
}
