public import Foundation

public struct Comment: Identifiable, Hashable, Sendable {
    public let id: Int
    public let author: String?
    public let date: Date
    public let text: RichText
    let replyIDs: [Int]
}

/// A comment and its place in the discussion.
struct ThreadedComment: Hashable, Sendable {
    let comment: Comment
    let parentID: Int?
    let depth: Int
}
