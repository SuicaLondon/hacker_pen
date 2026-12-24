import HackerPenKit
import SwiftUI

/// A member's public details. Shown as a sheet.
struct ProfileView: View {
    private enum Phase {
        case loading
        case loaded(UserProfile)
        case missing
        case failed(RequestFailure)
    }

    let id: String
    let hackerNews: HackerNewsClient

    @State private var phase = Phase.loading
    @State private var isRefreshing = false
    @State private var refreshFailed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.paper)
                .navigationTitle("Profile")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem {
                        Button("Refresh", systemImage: "arrow.clockwise") {
                            Task { await load(refresh: true) }
                        }
                        .disabled(isRefreshing)
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .task { await load(refresh: false) }
        .alert("Could not refresh this profile.", isPresented: $refreshFailed) {}
        #if os(macOS)
        .frame(width: 420, height: 480)
        #endif
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .loading:
            LoadingView(label: "Loading profile")
        case .loaded(let profile):
            ProfileDetails(profile: profile)
                .refreshable { await load(refresh: true) }
        case .missing:
            EmptyStateView(title: "User not found.", symbol: "person.slash")
        case .failed(let failure):
            FailureView(title: "Unable to load user profile.", message: failure.message) {
                Button("Retry") {
                    phase = .loading
                    Task { await load(refresh: true) }
                }
            }
        }
    }

    private func load(refresh: Bool) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            phase = try await hackerNews.profile(id, refresh: refresh).map(Phase.loaded) ?? .missing
        } catch {
            if case .loaded = phase {
                refreshFailed = true
            } else {
                phase = .failed(RequestFailure(error))
            }
        }
    }
}

private struct ProfileDetails: View {
    let profile: UserProfile

    var body: some View {
        ThemedForm {
            Section {
                HStack(spacing: Spacing.medium) {
                    Text(profile.id.prefix(1).uppercased())
                        .font(.title2.monospaced().bold())
                        .foregroundStyle(.brand)
                        .frame(width: 48, height: 48)
                        .background(.highlight, in: .rect(cornerRadius: 4))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(profile.id)
                            .font(.headline)
                            .foregroundStyle(.ink)
                            .textSelection(.enabled)
                        Text("Hacker News user")
                            .font(.metadata)
                            .foregroundStyle(.inkMuted)
                    }
                }
            }
            Section("Account") {
                LabeledContent("Joined") {
                    Text(profile.joined, format: .iso8601.year().month().day())
                        .textSelection(.enabled)
                }
                LabeledContent("Karma") {
                    Text(profile.karma, format: .number)
                        .textSelection(.enabled)
                }
                LabeledContent("Submitted") {
                    Text(profile.submissionCount, format: .number)
                        .textSelection(.enabled)
                }
            }
            Section("About") {
                if let about = profile.about {
                    RichTextView(text: about)
                } else {
                    Text("No bio.")
                        .foregroundStyle(.inkMuted)
                }
            }
        }
    }
}
