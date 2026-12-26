public import Foundation

public struct UserProfile: Hashable, Sendable {
    public let id: String
    public let joined: Date
    public let karma: Int
    public let about: RichText?
    public let submissionCount: Int
}
