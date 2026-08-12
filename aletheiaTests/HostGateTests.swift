//
//  HostGateTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Testing
import Foundation
@testable import aletheia

@Suite("HostGate")
struct HostGateTests {

    actor Peak {
        private var current = 0
        private(set) var highest = 0

        func enter() {
            current += 1
            highest = max(highest, current)
        }

        func leave() {
            current -= 1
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

    @Test
    func respectsLimit() async throws {
        let gate = HostGate(limit: 3)
        let peak = Peak()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 {
                group.addTask {
                    try? await gate.execute(host: "example.com") {
                        await peak.enter()
                        try? await Task.sleep(for: .milliseconds(20))
                        await peak.leave()
                    }
                }
            }
        }

        #expect(await peak.highest <= 3)
    }

    @Test
    func handsOffWithoutAGap() async throws {
        let gate = HostGate(limit: 1)
        let peak = Peak()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    try? await gate.execute(host: "example.com") {
                        await peak.enter()
                        try? await Task.sleep(for: .milliseconds(10))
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

        await withTaskGroup(of: Void.self) { group in
            for host in ["a.example", "b.example", "c.example"] {
                group.addTask {
                    try? await gate.execute(host: host) {
                        await peak.enter()
                        try? await Task.sleep(for: .milliseconds(30))
                        await peak.leave()
                    }
                }
            }
        }

        #expect(await peak.highest == 3)
    }

    @Test
    func honoursOverrides() async throws {
        let gate = HostGate(limit: 3, overrides: ["slow.example": 1])
        let slow = Peak()
        let fast = Peak()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<6 {
                group.addTask {
                    try? await gate.execute(host: "slow.example") {
                        await slow.enter()
                        try? await Task.sleep(for: .milliseconds(20))
                        await slow.leave()
                    }
                }
                group.addTask {
                    try? await gate.execute(host: "fast.example") {
                        await fast.enter()
                        try? await Task.sleep(for: .milliseconds(20))
                        await fast.leave()
                    }
                }
            }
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

        var ran = false
        try await gate.execute(host: nil) { ran = true }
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
        try await Task.sleep(for: .milliseconds(50))
        waiter.cancel()

        await #expect(throws: CancellationError.self) { try await waiter.value }

        await latch.open()
        await occupant.value

        let peak = Peak()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<5 {
                group.addTask {
                    try? await gate.execute(host: "example.com") {
                        await peak.enter()
                        try? await Task.sleep(for: .milliseconds(10))
                        await peak.leave()
                    }
                }
            }
        }
        #expect(await peak.highest == 1)
    }
}
