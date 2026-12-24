import HackerPenKit
import SwiftUI

#if os(macOS)
/// The content of the settings window.
struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("AI", systemImage: "sparkles") {
                SavedKeysReader { AIForm() }
            }
            Tab("Translation", systemImage: "translate") {
                ThemedForm { TranslationSection() }
            }
            Tab("Privacy", systemImage: "hand.raised") {
                PrivacyPolicyView()
            }
        }
        .frame(width: 560, height: 480)
    }
}

private struct AIForm: View {
    @State private var editedProvider: AIProvider?

    var body: some View {
        ThemedForm {
            Section { ActiveModelRow() }
            KeysSection(editedProvider: $editedProvider)
            ModelSections()
        }
        .sheet(item: $editedProvider) { KeyEditor(provider: $0) }
    }
}
#else
/// All settings. Shown as a sheet.
struct SettingsView: View {
    @Environment(AISettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section("AI") {
                    NavigationLink {
                        KeysPage()
                    } label: {
                        LabeledContent("Providers & keys") {
                            if let count = settings.keyHints?.count {
                                Text(count == 0 ? "No keys added" : "\(count) keys saved")
                            }
                        }
                    }
                    NavigationLink {
                        ModelsPage()
                    } label: {
                        ActiveModelRow()
                    }
                }
                TranslationSection()
                ReadingSection()
                Section {
                    NavigationLink("Privacy Policy") {
                        PrivacyPolicyView()
                            .navigationTitle("Privacy Policy")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Changes are saved automatically.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .task { try? await settings.loadKeys() }
    }
}

private struct KeysPage: View {
    @State private var editedProvider: AIProvider?

    var body: some View {
        SavedKeysReader {
            ThemedForm { KeysSection(editedProvider: $editedProvider) }
        }
        .background(.paper)
        .navigationTitle("Providers & keys")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editedProvider) { KeyEditor(provider: $0) }
    }
}

private struct ModelsPage: View {
    @State private var editedProvider: AIProvider?
    @Environment(AISettings.self) private var settings

    var body: some View {
        SavedKeysReader {
            ThemedForm {
                ModelSections()
                // Without a key there is nothing to choose from, so the way to add one is right here.
                if settings.providersWithKey.isEmpty {
                    KeysSection(editedProvider: $editedProvider)
                }
            }
        }
        .background(.paper)
        .navigationTitle("Active model")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editedProvider) { KeyEditor(provider: $0) }
    }
}
#endif
