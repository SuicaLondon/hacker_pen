import Foundation
import HackerPenKit

extension RequestFailure {
    var message: LocalizedStringResource {
        switch self {
        case .offline: "You appear to be offline. Check your connection and try again."
        case .timedOut: "The server took too long to answer. Please try again."
        case .status(let code): "The server answered with error \(code, format: .number.grouping(.never)). Please try again."
        case .unexpectedResponse: "The server sent an answer that Hacker Pen cannot read. Please try again."
        case .connectionFailed: "The connection failed. Please try again."
        }
    }
}

extension AIFailure {
    var message: LocalizedStringResource {
        switch self {
        case .missingKey: "Add an AI API key in Settings first."
        case .missingModel: "Choose a provider and model in Settings first."
        case .keyRejected: "The provider rejected this API key. Check your key and permissions."
        case .pageUnavailable: "The web page could not be loaded. Please try again."
        case .pageHasNoText: "The web page has no text to summarize."
        case .connection(let failure): failure.message
        case .modelListUnavailable: "Could not load models from this provider. Please try again."
        case .provider(let message): "\(message)"
        case .declined: "The model declined to answer. Try another model in Settings."
        case .answerCutOff: "The answer was too long and was cut off. Please try again."
        case .noAnswer: "The model sent an empty answer. Please try again."
        }
    }
}

extension ArticlePage.Failure {
    var message: LocalizedStringResource {
        switch self {
        case .notLoaded(let explanation), .linkNotLoaded(let explanation): "\(explanation)"
        case .notWebPage: "This story is not a web page."
        case .stopped: "The page stopped working. It may need more memory than there is."
        }
    }
}

extension Feed {
    /// The heading of the list.
    var title: LocalizedStringResource {
        switch self {
        case .top: "Top Stories"
        case .new: "New Stories"
        case .best: "Best Stories"
        case .ask: "Ask HN"
        case .show: "Show HN"
        }
    }

    /// The short name in a tab bar or picker.
    var name: LocalizedStringResource {
        switch self {
        case .top: LocalizedStringResource("Top", comment: "Short name of the list of top stories.")
        case .new: LocalizedStringResource("New", comment: "Short name of the list of new stories.")
        case .best: LocalizedStringResource("Best", comment: "Short name of the list of best stories.")
        case .ask: LocalizedStringResource("Ask", comment: "Short name of the list “Ask HN”.")
        case .show: LocalizedStringResource("Show", comment: "Short name of the list “Show HN”.")
        }
    }

    var symbol: String {
        switch self {
        case .top: "flame"
        case .new: "clock"
        case .best: "trophy"
        case .ask: "questionmark.bubble"
        case .show: "sparkles.rectangle.stack"
        }
    }
}

extension Story {
    var displayTitle: String {
        title ?? String(localized: "Untitled", comment: "Title of a story that has none.")
    }

    var displayAuthor: String { author ?? .unknownAuthor }
}

extension Comment {
    var displayAuthor: String { author ?? .unknownAuthor }
}

extension String {
    fileprivate static var unknownAuthor: String {
        String(localized: "unknown", comment: "Name of an author who is not known.")
    }
}

extension RelativeTime {
    /// For running text, such as “5m ago”.
    var label: LocalizedStringResource {
        switch self {
        case .now: "just now"
        case .minutes(let count): "\(count)m ago"
        case .hours(let count): "\(count)h ago"
        case .days(let count): "\(count)d ago"
        case .date(let date): "\(date, format: .dateTime.month(.abbreviated).day())"
        }
    }

    /// For VoiceOver, which reads “m” and “h” as minutes and hours, but “d” as a letter.
    var spokenLabel: LocalizedStringResource {
        if case .days(let count) = self { "\(count) days ago" } else { label }
    }

    /// For a line of short facts, such as “5M”.
    var shortLabel: LocalizedStringResource {
        switch self {
        case .now: LocalizedStringResource("NOW", comment: "Age of a story that is less than a minute old.")
        case .minutes(let count): LocalizedStringResource("\(count)M", comment: "Age of a story in minutes.")
        case .hours(let count): LocalizedStringResource("\(count)H", comment: "Age of a story in hours.")
        case .days(let count): LocalizedStringResource("\(count)D", comment: "Age of a story in days.")
        case .date(let date): "\(date.formatted(.dateTime.month(.abbreviated).day()).localizedUppercase)"
        }
    }
}
