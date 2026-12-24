/// Loads a story's comments and hands them over in reading order while they arrive.
struct DiscussionLoader: Sendable {
    private enum Event: Sendable {
        case arrival(Int, Comment?)
        /// It is time to hand over what arrived since the last batch.
        case delivery
    }

    let client: HackerNewsClient
    private let maximumConcurrentRequests = 16
    /// Keeps a large discussion from updating the screen for every single comment.
    var minimumTimeBetweenBatches: Duration = .milliseconds(80)

    /// Every batch continues exactly where the previous one stopped, so a list can append it without moving what is already on screen.
    func batches(for story: Story, refresh: Bool) -> AsyncThrowingStream<[ThreadedComment], any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await load(story, refresh: refresh) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    @concurrent
    private func load(
        _ story: Story,
        refresh: Bool,
        deliver: @Sendable ([ThreadedComment]) -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Event.self) { group in
            var order = ReadingOrder(topLevel: story.commentIDs)
            // A stack whose last element is the next comment to request, so that the top of the discussion loads first.
            var waiting = Array(story.commentIDs.reversed())
            var running = 0
            var batch: [ThreadedComment] = []
            var nextDelivery = ContinuousClock.now
            var isDeliveryPlanned = false

            func startWaitingRequests() {
                while running < maximumConcurrentRequests, let id = waiting.popLast() {
                    running += 1
                    group.addTask { .arrival(id, try await client.comment(id, refresh: refresh)) }
                }
            }

            startWaitingRequests()
            while running > 0, let event = try await group.next() {
                try Task.checkCancellation()
                switch event {
                case .arrival(let id, let comment):
                    running -= 1
                    waiting.append(contentsOf: (comment?.replyIDs ?? []).reversed())
                    startWaitingRequests()

                    batch += order.insert(comment, for: id)
                    if !batch.isEmpty, !isDeliveryPlanned {
                        isDeliveryPlanned = true
                        group.addTask { [nextDelivery] in
                            try await Task.sleep(until: nextDelivery)
                            return .delivery
                        }
                    }
                case .delivery:
                    deliver(batch)
                    batch = []
                    isDeliveryPlanned = false
                    nextDelivery = .now + minimumTimeBetweenBatches
                }
            }
            if !batch.isEmpty { deliver(batch) }
            group.cancelAll()
        }
    }
}

/// Turns comments that arrive in any order into the order in which they are read: each comment, then its replies.
struct ReadingOrder {
    private struct Position {
        let id: Int
        let parentID: Int?
        let depth: Int
    }

    private enum Arrival {
        case comment(Comment)
        /// The comment and everything below it stays out of the discussion.
        case hidden
    }

    /// A stack whose last element is the next comment to read.
    private var unread: [Position]
    private var arrivals: [Int: Arrival] = [:]
    private var readIDs: Set<Int> = []

    init(topLevel ids: [Int]) {
        unread = ids.reversed().map { Position(id: $0, parentID: nil, depth: 0) }
    }

    /// Stores what arrived for `id` and returns the comments that can be read now.
    mutating func insert(_ comment: Comment?, for id: Int) -> [ThreadedComment] {
        arrivals[id] = comment.map(Arrival.comment) ?? .hidden

        var readable: [ThreadedComment] = []
        while let position = unread.last, arrivals[position.id] != nil || readIDs.contains(position.id) {
            unread.removeLast()
            // A comment that was moved can still be listed in its old place too.
            guard readIDs.insert(position.id).inserted,
                case .comment(let comment)? = arrivals.removeValue(forKey: position.id)
            else { continue }

            if comment.text.isEmpty {
                // Nothing to show, but its replies still belong to the discussion.
                unread += comment.replyIDs.reversed().map {
                    Position(id: $0, parentID: position.parentID, depth: position.depth)
                }
            } else {
                readable.append(ThreadedComment(comment: comment, parentID: position.parentID, depth: position.depth))
                unread += comment.replyIDs.reversed().map {
                    Position(id: $0, parentID: comment.id, depth: position.depth + 1)
                }
            }
        }
        return readable
    }
}
