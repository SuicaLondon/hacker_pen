import HackerPenKit
import SwiftUI

/// Fills the space of content that is still loading.
struct LoadingView: View {
    let label: LocalizedStringResource

    var body: some View {
        ProgressView(label)
            .foregroundStyle(.inkMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Spacing.xLarge)
            .announcesWaiting(label)
    }
}

/// Fills the space of content that does not exist.
///
/// The standard colors of the system would be translucent, and hard to see beside an article on the Mac.
struct EmptyStateView: View {
    let title: LocalizedStringKey
    let symbol: String
    var message: LocalizedStringKey?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
                .foregroundStyle(.ink)
        } description: {
            if let message {
                Text(message)
                    .foregroundStyle(.inkMuted)
            }
        }
    }
}

/// Fills the space of content that could not be loaded, and offers a way out.
struct FailureView<Actions: View>: View {
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    @ViewBuilder let actions: Actions

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.ink)
        } description: {
            Text(message)
                .foregroundStyle(.inkMuted)
        } actions: {
            actions
                .contentButtonStyle()
        }
        .onAppear { announce(title) }
    }
}

extension View {
    /// Explains above the content why it is not the newest. A reader who has scrolled down sees it too.
    func refreshFailureBar(_ failure: Binding<RequestFailure?>) -> some View {
        // The condition is inside of the bar, because one around it would make the content again.
        safeAreaBar(edge: .top, spacing: 0) {
            if let current = failure.wrappedValue {
                RefreshFailureBar(failure: current) { failure.wrappedValue = nil }
            }
        }
    }
}

private struct RefreshFailureBar: View {
    let failure: RequestFailure
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Label("Could not refresh.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.danger)
                Text(failure.message)
                    .font(.footnote)
                    .foregroundStyle(.ink)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.medium)
            Button(action: dismiss) {
                Label("Dismiss", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .frame(minWidth: minimumTargetSize, minHeight: minimumTargetSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .background(.surface, in: .rect(cornerRadius: 12))
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.xSmall)
        .onAppear { announce("Could not refresh.") }
    }
}

extension View {
    /// Turns an icon into a spinner of the same size.
    func spinner(_ label: LocalizedStringKey, when isBusy: Bool) -> some View {
        opacity(isBusy ? 0 : 1)
            .overlay {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(label)
                }
            }
    }
}
