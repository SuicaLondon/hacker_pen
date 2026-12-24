import HackerPenKit
import SwiftUI

/// Adds, replaces or removes the key of one provider. Shown as a sheet.
struct KeyEditor: View {
    private enum Field {
        case hidden
        case visible
    }

    let provider: AIProvider

    @State private var key = ""
    @State private var showsKey = false
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var confirmsRemoval = false
    @FocusState private var focus: Field?
    @Environment(AISettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let keyHint = settings.keyHints?[provider]
        NavigationStack {
            ThemedForm {
                Section {
                    HStack(spacing: Spacing.small) {
                        // A secure field cannot show its text, so there are two fields for the same key.
                        if showsKey {
                            TextField("API key", text: $key)
                                .focused($focus, equals: .visible)
                        } else {
                            SecureField("API key", text: $key)
                                .focused($focus, equals: .hidden)
                        }
                        Button {
                            showsKey.toggle()
                            focus = showsKey ? .visible : .hidden
                        } label: {
                            Label(showsKey ? "Hide key" : "Show key", systemImage: showsKey ? "eye.slash" : "eye")
                                .labelStyle(.iconOnly)
                                .frame(minWidth: minimumTargetSize, minHeight: minimumTargetSize)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.borderless)
                        .help(showsKey ? "Hide key" : "Show key")
                    }
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.done)
                    .onSubmit(save)
                } header: {
                    Text(keyHint == nil ? "New key" : "Replace key")
                } footer: {
                    Text("The key is saved in the Keychain on this device. It is only sent to \(provider.name).")
                }

                if let keyHint {
                    Section("Saved key") {
                        LabeledContent("API key saved", value: keyHint)
                        Button("Remove API key", role: .destructive) { confirmsRemoval = true }
                            .confirmationDialog("Remove the \(provider.name) API key?", isPresented: $confirmsRemoval) {
                                Button("Remove API key", role: .destructive, action: remove)
                            } message: {
                                Text("Summaries and translations with \(provider.name) stop working until you add a key again.")
                            }
                    }
                }
            }
            .navigationTitle("\(provider.name) API key")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        Text("Save")
                            #if os(macOS)
                            // The default button of a sheet is filled.
                            .filledButtonLabel()
                            #endif
                    }
                    .disabled(!canSave)
                }
            }
        }
        .disabled(isSaving)
        .interactiveDismissDisabled(isSaving)
        .onAppear { focus = .hidden }
        .alert("Could not save changes. Please try again.", isPresented: $saveFailed) {}
        #if os(macOS)
        .frame(width: 440, height: keyHint == nil ? 220 : 340)
        #endif
    }

    private var canSave: Bool {
        !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard canSave else { return }
        change { try await settings.saveKey(key, for: provider) }
    }

    private func remove() {
        change { try await settings.removeKey(for: provider) }
    }

    private func change(_ action: @escaping () async throws -> Void) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await action()
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }
}
