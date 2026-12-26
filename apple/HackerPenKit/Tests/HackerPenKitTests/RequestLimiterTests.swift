import Synchronization
import Testing
@testable import HackerPenKit

struct RequestLimiterTests {
    private struct Failure: Error {}

    @Test func `Only a few requests run at the same time, even when some of them fail`() async {
        let limiter = RequestLimiter(places: 2)
        let running = Mutex(0)
        let most = Mutex(0)
        let finished = await withTaskGroup { group in
            for index in 0..<10 {
                group.addTask {
                    try? await limiter.run {
                        let count = running.withLock { $0 += 1; return $0 }
                        most.withLock { $0 = max($0, count) }
                        defer { running.withLock { $0 -= 1 } }
                        try await Task.sleep(for: .milliseconds(1))
                        if index.isMultiple(of: 3) { throw Failure() }
                    }
                }
            }
            return await group.reduce(0) { count, _ in count + 1 }
        }
        #expect(finished == 10)
        #expect(most.withLock { $0 } == 2)
    }
}
