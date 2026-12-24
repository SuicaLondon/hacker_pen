import Foundation

/// Fast, inexpensive models that suit reading, best first.
enum ModelCatalog {
    /// The models to offer. Only models that the provider lists for the key are included.
    static func recommended(for provider: AIProvider, from available: [String]) -> [String] {
        preferred(for: provider).compactMap { model in
            if available.contains(model) { return model }
            // Some accounts only list dated versions, such as `model-2026-03-17`.
            return available
                .filter { $0.hasPrefix("\(model)-") && isDate($0.dropFirst(model.count + 1)) }
                .max()
        }
    }

    private static func preferred(for provider: AIProvider) -> [String] {
        switch provider {
        case .openAI: ["gpt-6-luna", "gpt-5.6-luna"]
        case .anthropic: ["claude-haiku-5-5"]
        case .gemini: ["gemini-3.5-flash-lite", "gemini-3.8-flash"]
        }
    }

    private static func isDate(_ suffix: Substring) -> Bool {
        suffix.wholeMatch(of: /\d{8}|\d{4}-\d{2}-\d{2}/) != nil
    }
}
