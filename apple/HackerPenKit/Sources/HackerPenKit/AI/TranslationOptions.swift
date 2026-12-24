/// The language for summaries and translations. Raw values are used in prompts and stored in settings.
public enum TargetLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case traditionalChinese = "Chinese (Traditional)"
    case simplifiedChinese = "Chinese (Simplified)"
    case english = "English"
    case japanese = "Japanese"
    case korean = "Korean"
    case french = "French"
    case german = "German"
    case spanish = "Spanish"
    case portuguese = "Portuguese"
    case italian = "Italian"
    case vietnamese = "Vietnamese"
    case thai = "Thai"

    public var id: Self { self }
}

/// How a translated comment is shown. Raw values are stored in settings.
public enum TranslationDisplay: String, CaseIterable, Identifiable, Codable, Sendable {
    case replaceOriginal
    case paragraphPairs

    public var id: Self { self }
}
