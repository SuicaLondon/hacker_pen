import SwiftUI

/// Tells VoiceOver about something that happened away from where the reader is, once it has said everything else.
func announce(_ message: LocalizedStringResource) {
    var text = AttributedString(localized: message)
    text.accessibilitySpeechAnnouncementPriority = .low
    AccessibilityNotification.Announcement(text).post()
}

extension View {
    /// Tells VoiceOver what the reader is waiting for, unless it arrives in a moment.
    func announcesWaiting(_ label: LocalizedStringResource) -> some View {
        task {
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            announce(label)
        }
    }
}
