//
//  ReadingFormatTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("ReadingFormat")
struct ReadingFormatTests {

    @Test
    func underMinute() {
        #expect(ReadingFormat.duration(0) == "0s")
        #expect(ReadingFormat.duration(45) == "45s")
        #expect(ReadingFormat.duration(59) == "59s")
    }

    @Test
    func negative() {
        #expect(ReadingFormat.duration(-5) == "0s")
    }

    @Test
    func overMinute() {
        #expect(ReadingFormat.duration(60) != "60s")
        #expect(ReadingFormat.duration(3_900) != "3900s")
    }

    @Test
    func chapter() {
        #expect(ReadingFormat.chapter(12) == "Chapter 12")
        #expect(ReadingFormat.chapter(12.0001) == "Chapter 12")
        #expect(ReadingFormat.chapter(12.5) == "Chapter 12.5")
        #expect(ReadingFormat.chapter(0) == "Chapter 0")
    }

    @Test
    func relativeDays() throws {
        let now = Date.now
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: now))

        #expect(ReadingFormat.dayLabel(for: now.localDayKey) == "Today")
        #expect(ReadingFormat.dayLabel(for: yesterday.localDayKey) == "Yesterday")
    }

    @Test(arguments: [
            (600.0, "10 minutes"),
            (18_000.0, "5 hours"),
            (259_200.0, "3 days"),
            (1_814_400.0, "3 weeks"),
            (6_048_000.0, "2 months"),
            (34_560_000.0, "1 year"),
        ])
    func span(seconds: TimeInterval, expected: String) throws {
        let start = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 10, hour: 12)))

        let span = ReadingFormat.span(from: start, to: start.addingTimeInterval(seconds))

        #expect(span == expected)
    }

    @Test
    func spanBackwards() {
        let start = Date.now

        let span = ReadingFormat.span(from: start, to: start.addingTimeInterval(-60))

        #expect(span == "0 minutes")
    }

    @Test
    func olderDay() {
        let label = ReadingFormat.dayLabel(for: 20_200_115)

        #expect(!label.isEmpty)
        #expect(label != "Today")
        #expect(label != "Yesterday")
    }
}
