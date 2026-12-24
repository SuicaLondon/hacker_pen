public import Foundation

/// How long ago something was posted, in the largest unit that fits. Older than a week is a date.
public enum RelativeTime: Hashable, Sendable {
    case now
    case minutes(Int)
    case hours(Int)
    case days(Int)
    case date(Date)

    public init(from date: Date, to now: Date = .now) {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        self = switch minutes {
        case ..<1: .now
        case ..<60: .minutes(minutes)
        case ..<(24 * 60): .hours(minutes / 60)
        case ..<(7 * 24 * 60): .days(minutes / (24 * 60))
        default: .date(date)
        }
    }
}
