import Foundation
import Testing
@testable import HackerPenKit

struct RelativeTimeTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test(arguments: [
        (-30, .now),
        (59, .now),
        (60, .minutes(1)),
        (59 * 60, .minutes(59)),
        (60 * 60, .hours(1)),
        (23 * 3_600 + 3_599, .hours(23)),
        (86_400, .days(1)),
        (6 * 86_400 + 86_399, .days(6)),
    ] as [(TimeInterval, RelativeTime)])
    func `The largest unit that fits is used`(age: TimeInterval, expected: RelativeTime) {
        #expect(RelativeTime(from: Self.now - age, to: Self.now) == expected)
    }

    @Test func `A week and older is a date`() {
        let date = Self.now - 7 * 86_400
        #expect(RelativeTime(from: date, to: Self.now) == .date(date))
    }
}
