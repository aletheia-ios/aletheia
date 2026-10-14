//
//  HostGateTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Testing
import Foundation
@testable import aletheia

@Suite("HostGate", .timeLimit(.minutes(1)))
struct HostGateTests {

    actor Peak {
        private var current = 0
        private(set) var highest = 0
        private var watchers: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

        func enter() {
            current += 1
            highest = max(highest, current)
            let ready = watchers.filter { $0.target <= highest }
            watchers.removeAll { $0.target <= highest }
            for watcher in ready { watcher.continuation.resume() }
        }

        func leave() {
            current -= 1
        }

        func reached(_ target: Int) async {
            guard highest < target else { return }
            await withCheckedContinuation { watchers.append((target, $0)) }
        }
    }

    actor Latch {
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var opened = false

        func wait() async {
            guard !opened else { return }
            await withCheckedContinuation { waiters.append($0) }
        }

        func open() {
            opened = true
            for waiter in waiters { waiter.resume() }
            waiters = []
        }
    }

    private func parked(_ count: Int, on host: String, in gate: HostGate) async {
        while await gate.queued(host) < count { await Task.yield() }
    }

    private func hold(
        _ requests: Int, on host: String, in gate: HostGate, running: Int, peak: Peak
    ) async {
        let latch = Latch()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<requests {
                group.addTask {
                    try? await gate.execute(host: host) {
                        await peak.enter()
                        await latch.wait()
                        await peak.leave()
                    }
                }
            }
            await peak.reached(running)
            await parked(requests - running, on: host, in: gate)
            await latch.open()
        }
    }

    @Test
    func respectsLimit() async throws {
        let gate = HostGate(limit: 3)
        let peak = Peak()

        await hold(20, on: "example.com", in: gate, running: 3, peak: peak)

        #expect(await peak.highest == 3)
    }

    @Test
    func handsOffWithoutAGap() async throws {
        let gate = HostGate(limit: 1)
        let peak = Peak()
        let latch = Latch()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    try? await gate.execute(host: "example.com") {
                        await peak.enter()
                        await latch.wait()
                        await peak.leave()
                    }
                }
            }
            await peak.reached(1)
            await parked(9, on: "example.com", in: gate)
            await latch.open()
            for _ in 0..<10 {
                group.addTask {
                    try? await gate.execute(host: "example.com") {
                        await peak.enter()
                        await peak.leave()
                    }
                }
            }
        }

        #expect(await peak.highest == 1)
    }

    @Test
    func separatesHosts() async throws {
        let gate = HostGate(limit: 1)
        let peak = Peak()
        let latch = Latch()

        await withTaskGroup(of: Void.self) { group in
            for host in ["a.example", "b.example", "c.example"] {
                group.addTask {
                    try? await gate.execute(host: host) {
                        await peak.enter()
                        await latch.wait()
                        await peak.leave()
                    }
                }
            }
            await peak.reached(3)
            await latch.open()
        }

        #expect(await peak.highest == 3)
    }

    @Test
    func honoursOverrides() async throws {
        let gate = HostGate(limit: 3, overrides: ["slow.example": 1])
        let slow = Peak()
        let fast = Peak()
        let latch = Latch()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<6 {
                group.addTask {
                    try? await gate.execute(host: "slow.example") {
                        await slow.enter()
                        await latch.wait()
                        await slow.leave()
                    }
                }
                group.addTask {
                    try? await gate.execute(host: "fast.example") {
                        await fast.enter()
                        await latch.wait()
                        await fast.leave()
                    }
                }
            }
            await slow.reached(1)
            await fast.reached(3)
            await parked(5, on: "slow.example", in: gate)
            await parked(3, on: "fast.example", in: gate)
            await latch.open()
        }

        #expect(await slow.highest == 1)
        #expect(await fast.highest == 3)
    }

    @Test
    func passesHostlessThrough() async throws {
        let gate = HostGate(limit: 1)
        let latch = Latch()
        let occupant = Task {
            try? await gate.execute(host: "example.com") { await latch.wait() }
        }
        let ran = try await gate.execute(host: nil) { true }

        #expect(ran)

        await latch.open()
        await occupant.value
    }

    @Test
    func cancellationReleasesAWaiter() async throws {
        let gate = HostGate(limit: 1)
        let latch = Latch()
        let occupied = Latch()
        let occupant = Task {
            try? await gate.execute(host: "example.com") {
                await occupied.open()
                await latch.wait()
            }
        }
        await occupied.wait()
        let waiter = Task {
            try await gate.execute(host: "example.com") { }
        }
        await parked(1, on: "example.com", in: gate)

        waiter.cancel()

        await #expect(throws: CancellationError.self) { try await waiter.value }

        await latch.open()
        await occupant.value
        let peak = Peak()
        await hold(5, on: "example.com", in: gate, running: 1, peak: peak)

        #expect(await gate.queued("example.com") == 0)
        #expect(await peak.highest == 1)
    }
}
