import HackerPenKit
import SwiftUI

/// One row for the key of every provider.
struct KeysSection: View {
    @Binding var editedProvider: AIProvider?
    @Environment(AISettings.self) private var settings

    var body: some View {
        Section {
            ForEach(AIProvider.allCases) { provider in
                Button {
                    editedProvider = provider
                } label: {
                    KeyRow(provider: provider, keyHint: settings.keyHints?[provider])
                }
                .rowButtonStyle()
            }
        } header: {
            Text("Providers & keys")
        } footer: {
            Text("One API key per provider. Keys are stored only on this device.")
        }
    }
}

private struct KeyRow: View {
    let provider: AIProvider
    let keyHint: String?

    var body: some View {
        LabeledContent {
            HStack(spacing: Spacing.small) {
                if let keyHint {
                    Text("Saved · \(keyHint)")
                } else {
                    Text("Add key")
                        .foregroundStyle(.brand)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        } label: {
            Text(provider.name)
                .foregroundStyle(Color.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// The model that summarizes and translates now.
struct ActiveModelRow: View {
    @Environment(AISettings.self) private var settings

    var body: some View {
        LabeledContent("Active model") {
            if let active = settings.usableModel {
                Text(verbatim: "\(active.provider.name) · \(active.model)")
            } else if settings.keyHints != nil {
                Text("Not selected")
            }
        }
    }
}

/// The models that can be used now, grouped by provider.
struct ModelSections: View {
    @Environment(AISettings.self) private var settings

    var body: some View {
        let providers = settings.providersWithKey
        if providers.isEmpty {
            Section {
                Text("Add an API key to choose a model.")
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(providers) { provider in
                ProviderModels(provider: provider)
                    // Another key can have access to other models.
                    .id(settings.keyHints?[provider])
            }
        }
    }
}

private struct ProviderModels: View {
    private enum Phase {
        case loading
        case loaded([String])
        case failed(AIFailure)
    }

    let provider: AIProvider

    @State private var phase = Phase.loading
    @Environment(AISettings.self) private var settings

    var body: some View {
        Section("\(provider.name) models") {
            if let unlistedModel {
                ModelRow(model: unlistedModel, provider: provider)
                Text("This model is outside the recommended list. Your selection is unchanged.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            switch phase {
            case .loading:
                HStack(spacing: Spacing.small) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Loading models")
                        .foregroundStyle(.secondary)
                }
                .task { await load() }
                .announcesWaiting("Loading models")
            case .loaded(let models):
                if models.isEmpty {
                    Text("No recommended lightweight models are available for this key.")
                        .foregroundStyle(.secondary)
                    Button("Retry") { phase = .loading }
                }
                ForEach(models, id: \.self) { model in
                    ModelRow(model: model, provider: provider)
                }
            case .failed(let failure):
                Text(failure.message)
                    .foregroundStyle(.danger)
                Button("Retry") { phase = .loading }
            }
        }
    }

    /// The active model, when the reader could not choose it from this list.
    private var unlistedModel: String? {
        guard case .loaded(let models) = phase, let active = settings.activeModel,
            active.provider == provider, !models.contains(active.model)
        else { return nil }
        return active.model
    }

    private func load() async {
        do {
            phase = .loaded(try await settings.models(from: provider))
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(error)
        }
    }
}

private struct ModelRow: View {
    let model: String
    let provider: AIProvider
    @Environment(AISettings.self) private var settings

    var body: some View {
        let isActive = settings.activeModel?.provider == provider && settings.activeModel?.model == model
        Button {
            settings.activate(model, from: provider)
        } label: {
            HStack {
                Text(model)
                    .foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: "checkmark")
                    .foregroundStyle(.brand)
                    .opacity(isActive ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .rowButtonStyle()
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Shows its content once the saved keys are known.
struct SavedKeysReader<Content: View>: View {
    @ViewBuilder let content: Content

    @State private var hasFailed = false
    @Environment(AISettings.self) private var settings

    var body: some View {
        if settings.keyHints != nil {
            content
        } else if hasFailed {
            FailureView(title: "Failed to load settings.", message: "Your saved keys could not be read.") {
                Button("Retry") { hasFailed = false }
            }
        } else {
            LoadingView(label: "Loading settings")
                .task { await load() }
        }
    }

    private func load() async {
        do {
            try await settings.loadKeys()
        } catch {
            hasFailed = true
        }
    }
}
