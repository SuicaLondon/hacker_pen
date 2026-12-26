/// A part of a front page, with one or more stories that look the same.
///
/// The parts follow a rhythm. A photograph can bring its story into a large place, but not far away from its place in the feed.
/// The first story of a feed is always the first one here too.
public struct FrontPageSection: Identifiable, Sendable {
    public enum Kind: Sendable {
        /// The first story of all.
        case lead
        /// A single large story between smaller ones.
        case feature
        /// Large stories side by side.
        case cards
        /// Stories with small pictures.
        case rows
    }

    /// The rhythm repeats after so many stories, whatever the number of columns. Until these are complete, one more story can
    /// change the places of the others.
    static let period = 10

    public let kind: Kind
    /// In the order of the feed.
    public let stories: [Story]
    /// How many stories are in the sections before this one.
    public let id: Int
    /// How many sections before this one are of the same kind.
    public let number: Int

    /// Every group shares its places among its own stories.
    private static func rhythm(columns: Int, hasCards: Bool) -> [[(kind: Kind, count: Int)]] {
        switch columns {
        case 1: [[(.feature, 1), (.rows, 2)], [(.feature, 1), (.rows, 3)], [(.feature, 1), (.rows, 2)]]
        case _ where !hasCards: [[(.feature, 1), (.rows, 4)], [(.feature, 1), (.rows, 4)]]
        case 2: [[(.feature, 1), (.cards, 2), (.rows, 4)], [(.feature, 1), (.rows, 2)]]
        default: [[(.feature, 1), (.cards, 3), (.rows, 6)]]
        }
    }

    /// - Parameters:
    ///   - columns: How many cards fit side by side, from one to three.
    ///   - look: What there is to see of a story.
    public static func sections(of stories: [Story], columns: Int, look: (Story) -> StoryLook?) -> [FrontPageSection] {
        var sections: [FrontPageSection] = []
        var count = 0
        while count < stories.count {
            // Cards without any photograph would be the same block of words again and again.
            let candidates = stories.dropFirst(count).prefix(columns == 2 ? 7 : period)
            let photoCount = candidates.dropFirst(count == 0 ? 1 : 0).count { look($0) == .photo }
            // The first one is for the single story, except where that is the first of all.
            for group in rhythm(columns: columns, hasCards: photoCount > (count == 0 ? 0 : 1)) {
                var waiting = stories.dropFirst(count).prefix(group.reduce(0) { $0 + $1.count })
                for (kind, size) in group where !waiting.isEmpty {
                    let isLead = count == 0
                    let photos = isLead || kind == .rows ? [] : waiting.filter { look($0) == .photo }.prefix(size)
                    let others = waiting.filter { story in !photos.contains { $0.id == story.id } }.prefix(size - photos.count)
                    let chosen = Set((photos + others).map(\.id))
                    sections.append(.init(
                        kind: isLead ? .lead : kind, stories: waiting.filter { chosen.contains($0.id) }, id: count,
                        number: sections.count { $0.kind == kind }
                    ))
                    waiting.removeAll { chosen.contains($0.id) }
                    count += chosen.count
                }
            }
        }
        return sections
    }
}
