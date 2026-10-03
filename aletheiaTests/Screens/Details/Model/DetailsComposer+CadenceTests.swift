//
//  DetailsComposer+CadenceTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("DetailsComposer.Cadence")
struct DetailsComposerCadenceTests {

    private typealias Cadence = DetailsComposer.Cadence

    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func weekly(_ count: Int) -> [Date] {
        (0..<count).map { start.addingTimeInterval(Double($0) * 7 * 86400) }
    }

    @Test(arguments: [Publication.Completed, .Cancelled])
    func finished(publication: Publication) {
        let resolved = Cadence.resolve(events: weekly(10), claim: (publication, "Source"))

        #expect(resolved.state == .finished(publication, source: "Source"))
    }

    @Test
    func hiatus() {
        let resolved = Cadence.resolve(events: weekly(10), claim: (.Hiatus, nil))

        #expect(resolved.state == .hiatus(source: nil))
    }

    @Test
    func tooFew() {
        let empty = Cadence.resolve(events: [], claim: nil)
        let few = Cadence.resolve(events: weekly(3), claim: nil)

        #expect(empty.state == .none)
        #expect(few.state == .sparse(releases: 3))
    }

    @Test
    func predicted() {
        let events = weekly(8)
        let now = events.last!.addingTimeInterval(2 * 86400)

        let resolved = Cadence.resolve(events: events, claim: nil, now: now)

        #expect(resolved.state == .predicted(events.last!.addingTimeInterval(7 * 86400), .high))
        #expect(resolved.interval == 7)
    }

    @Test
    func overdue() {
        let events = weekly(8)
        let now = events.last!.addingTimeInterval(10 * 86400)

        let resolved = Cadence.resolve(events: events, claim: nil, now: now)

        #expect(resolved.state == .overdue(by: 3))
    }

    @Test
    func dormant() {
        let events = weekly(8)
        let now = events.last!.addingTimeInterval(120 * 86400)

        let resolved = Cadence.resolve(events: events, claim: nil, now: now)

        #expect(resolved.state == .dormant(since: events.last!))
    }

    @Test
    func irregular() {
        let days: [Double] = [0, 1, 15, 16, 30, 31, 45]
        let events = days.map { start.addingTimeInterval($0 * 86400) }
        let now = events.last!.addingTimeInterval(86400)

        let resolved = Cadence.resolve(events: events, claim: nil, now: now)

        #expect(resolved.state == .irregular)
    }

    @Test
    func forcedIsHedged() {
        let events = weekly(2)
        let now = events.last!.addingTimeInterval(86400)

        let resolved = Cadence.resolve(
            events: events, claim: nil, minimum: Cadence.Limits.forcedEvents, now: now)

        #expect(resolved.state == .predicted(events.last!.addingTimeInterval(7 * 86400), .medium))
    }

    @Test(arguments: [([3.0, 1, 2], 2.0), ([4.0, 1, 3, 2], 2.5), ([], 0)])
    func median(values: [Double], expected: Double) {
        let median = Cadence.median(values)

        #expect(median == expected)
    }

    @Test(arguments: [
            Cadence.State.finished(.Completed, source: nil), .sparse(releases: 1), .sparse(releases: 3),
            .irregular, .hiatus(source: nil), .dormant(since: Date(timeIntervalSince1970: 1_700_000_000)),
            .overdue(by: 3), .predicted(Date(timeIntervalSince1970: 1_700_000_000), .high),
            .predicted(Date(timeIntervalSince1970: 1_700_000_000), .medium),
        ])
    func detail(state: DetailsComposer.Cadence.State) {
        let detail = state.detail

        #expect(detail != nil)
    }

    @Test
    func noDetail() {
        let detail = Cadence.State.none.detail

        #expect(detail == nil)
    }
}
