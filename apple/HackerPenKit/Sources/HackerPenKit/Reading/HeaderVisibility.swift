public import CoreGraphics

/// Decides when the bar above an article hides, so that the article has the whole screen while the reader moves on.
public struct HeaderVisibility: Hashable, Sendable {
    private static let hidingTravel: CGFloat = 24
    private static let showingTravel: CGFloat = 16
    private static let alwaysShownNearTop: CGFloat = 8
    private static let neverHiddenNearTop: CGFloat = 80

    public private(set) var isHidden = false
    /// The highest position since the header appeared, or the lowest one since it disappeared.
    private var turningPoint: CGFloat = 0
    private var latest: CGFloat = 0
    /// The header has changed, and the page has not yet moved because of it.
    private var awaitsShift = false

    public init() {}

    /// Follows the reader to a distance from the top of the article.
    public mutating func move(to position: CGFloat) {
        defer { latest = position }
        if awaitsShift, isHidden ? position < latest : position > latest {
            // A web page measures from the header down, so it moves back a little when the header hides, and
            // forward when it returns. The reader has not moved.
            awaitsShift = false
            turningPoint = position
        }
        if isHidden {
            turningPoint = max(turningPoint, position)
            guard turningPoint - position >= Self.showingTravel || position <= Self.alwaysShownNearTop else { return }
        } else {
            turningPoint = min(turningPoint, position)
            guard position - turningPoint >= Self.hidingTravel, position >= Self.neverHiddenNearTop else { return }
        }
        isHidden.toggle()
        turningPoint = position
        awaitsShift = true
    }

    /// Goes on from a distance that the reader has not scrolled to.
    public mutating func jump(to position: CGFloat) {
        turningPoint = position
        latest = position
        awaitsShift = false
    }
}
