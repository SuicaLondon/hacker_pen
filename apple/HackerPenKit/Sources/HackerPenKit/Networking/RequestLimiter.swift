/// Lets only a few requests run at the same time. The others wait in the order in which they came.
actor RequestLimiter {
    private var freePlaces: Int
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(places: Int) {
        freePlaces = places
    }

    func run<Value: Sendable>(_ request: @Sendable () async throws -> Value) async rethrows -> Value {
        if freePlaces > 0 {
            freePlaces -= 1
        } else {
            await withCheckedContinuation { waiting.append($0) }
        }
        defer {
            if waiting.isEmpty { freePlaces += 1 } else { waiting.removeFirst().resume() }
        }
        return try await request()
    }
}
