/// A company whose models can summarize and translate with the reader's own API key.
///
/// Raw values are stored in settings and in the Keychain, so they must not change.
public enum AIProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case openAI = "openai"
    case anthropic
    case gemini

    public var id: Self { self }

    /// A brand name, which is the same in every language.
    public var name: String {
        switch self {
        case .openAI: "OpenAI"
        case .anthropic: "Anthropic"
        case .gemini: "Gemini"
        }
    }
}
