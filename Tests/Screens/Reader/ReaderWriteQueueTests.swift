//
//  ReaderWriteQueueTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import Testing

@testable import Aletheia

@MainActor
@Suite("ReaderWriteQueue", .timeLimit(.minutes(1)))
struct ReaderWriteQueueTests {
    private final class Log {
        var entries: [String] = []
    }

    private func slow(_ log: Log, _ entry: String) -> () async -> Void {
        {
            for _ in 0..<20 { await Task.yield() }
            log.entries.append(entry)
        }
    }

    @Test
    func operationsRunInEnqueueOrder() async {
        let queue = ReaderWriteQueue()
        let log = Log()

        queue.enqueue(slow(log, "first"))
        queue.enqueue { log.entries.append("second") }
        queue.enqueue { log.entries.append("third") }
        await queue.drain()

        #expect(log.entries == ["first", "second", "third"])
    }

    @Test
    func drainWaitsForOperationsEnqueuedWhileRunning() async {
        let queue = ReaderWriteQueue()
        let log = Log()

        queue.enqueue {
            log.entries.append("outer")
            queue.enqueue(self.slow(log, "inner"))
        }
        await queue.drain()

        #expect(log.entries == ["outer", "inner"])
    }

    @Test
    func drainOnEmptyQueueReturns() async {
        let queue = ReaderWriteQueue()

        await queue.drain()
        await queue.committed()
    }

    @Test
    func commitRunsAfterQueuedWork() async {
        let queue = ReaderWriteQueue()
        let log = Log()
        queue.enqueue(slow(log, "work"))

        await queue.commit { log.entries.append("commit") }

        #expect(log.entries == ["work", "commit"])
    }

    @Test
    func commitLeavesQueueUsable() async {
        let queue = ReaderWriteQueue()
        let log = Log()

        await queue.commit { log.entries.append("commit") }
        queue.enqueue { log.entries.append("after") }
        await queue.drain()
        await queue.committed()

        #expect(log.entries == ["commit", "after"])
    }
}
