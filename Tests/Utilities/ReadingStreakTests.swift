//
//  ReadingStreakTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("ReadingStreak")
struct ReadingStreakTests {

    private func noon(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(
            Calendar.current.date(
                from: DateComponents(year: year, month: month, day: day, hour: 12)))
    }

    @Test
    func currentEndingToday() throws {
        let days: Set<Int> = [20_260_101, 20_260_103, 20_260_104, 20_260_105]

        let run = ReadingStreak.current(days: days, asOf: try noon(2026, 1, 5))

        #expect(run == 3)
    }

    @Test
    func currentEndingYesterday() throws {
        let days: Set<Int> = [20_260_104, 20_260_105]

        let run = ReadingStreak.current(days: days, asOf: try noon(2026, 1, 6))

        #expect(run == 2)
    }

    @Test
    func currentBroken() throws {
        let days: Set<Int> = [20_260_104, 20_260_105]

        let run = ReadingStreak.current(days: days, asOf: try noon(2026, 1, 7))

        #expect(run == 0)
    }

    @Test
    func currentAcrossYear() throws {
        let days: Set<Int> = [20_251_231, 20_260_101]

        let run = ReadingStreak.current(days: days, asOf: try noon(2026, 1, 1))

        #expect(run == 2)
    }

    @Test
    func longest() {
        let days: Set<Int> = [20_260_130, 20_260_131, 20_260_201, 20_260_210, 20_260_211]

        #expect(ReadingStreak.longest(days: days) == 3)
    }

    @Test
    func empty() throws {
        #expect(ReadingStreak.longest(days: []) == 0)
        #expect(ReadingStreak.current(days: [], asOf: try noon(2026, 1, 5)) == 0)
    }

    @Test
    func dateRoundTrip() throws {
        let date = try #require(ReadingStreak.date(from: 20_260_115))

        #expect(date.localDayKey == 20_260_115)
    }
}
