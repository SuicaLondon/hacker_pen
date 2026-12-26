/// The five Hacker News story lists.
public enum Feed: String, CaseIterable, Identifiable, Sendable {
    case top, new, best, ask, show

    public var id: Self { self }

    var path: String { "\(rawValue)stories.json" }
}
