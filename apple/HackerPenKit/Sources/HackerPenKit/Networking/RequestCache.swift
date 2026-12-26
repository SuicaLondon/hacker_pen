/// Remembers answers in memory and shares a request that is already running.
actor RequestCache<Key: Hashable & Sendable, Value: Sendable> {
    private struct Entry {
        let value: Value
        let storedAt: ContinuousClock.Instant
    }

    private let lifetime: Duration
    private let capacity: Int
    private var entries: [Key: Entry] = [:]
    private var running: [Key: Task<Value, any Error>] = [:]

    init(lifetime: Duration, capacity: Int) {
        self.lifetime = lifetime
        self.capacity = capacity
    }

    /// Returns the remembered value while it is fresh, and loads it otherwise.
    ///
    /// `refresh` skips the remembered value. A failed load leaves it in place and throws.
    func value(
        for key: Key,
        refresh: Bool = false,
        load: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        if !refresh, let entry = entries[key], entry.storedAt.duration(to: .now) < lifetime {
            return entry.value
        }
        if let task = running[key] {
            return try await task.value
        }

        let task = Task { try await load() }
        running[key] = task
        defer { running[key] = nil }

        let value = try await task.value
        entries[key] = Entry(value: value, storedAt: .now)
        removeOldEntriesIfNeeded()
        return value
    }

    private func removeOldEntriesIfNeeded() {
        guard entries.count > capacity else { return }
        // Dropping a quarter at a time keeps the sort rare.
        let oldest = entries.sorted { $0.value.storedAt < $1.value.storedAt }.prefix(capacity / 4 + 1)
        for (key, _) in oldest {
            entries[key] = nil
        }
    }
}
