import HackerPenKit
import SwiftUI

/// The language of summaries and translations, and how a translated comment is shown.
struct TranslationSection: View {
    @Environment(AISettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Section {
            Picker("Language", selection: $settings.language) {
                ForEach(TargetLanguage.allCases) { language in
                    Text(language.name).tag(language)
                }
            }
            Picker("Display", selection: $settings.display) {
                ForEach(TranslationDisplay.allCases) { display in
                    Text(display.name).tag(display)
                }
            }
        } header: {
            #if os(iOS)
            Text("Translation")
            #endif
        } footer: {
            Text(settings.display.explanation)
        }
    }
}

extension TargetLanguage {
    /// The name in the language of the app.
    var name: String {
        Locale.current.localizedString(forIdentifier: identifier) ?? rawValue
    }
}

extension TranslationDisplay {
    fileprivate var name: LocalizedStringResource {
        switch self {
        case .replaceOriginal: "Replace original"
        case .paragraphPairs: "Paragraph pairs"
        }
    }

    fileprivate var explanation: LocalizedStringResource {
        switch self {
        case .replaceOriginal: "Show either the original comment or its translation."
        case .paragraphPairs: "Show each original paragraph followed by its translation."
        }
    }
}
