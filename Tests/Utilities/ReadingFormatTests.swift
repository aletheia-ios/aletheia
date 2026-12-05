//
//  ReadingFormatTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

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

    @Test(
        arguments: [
            ("", 12.0, nil),
            ("   ", 12.0, nil),
            ("12", 12.0, nil),
            ("Chapter 12", 12.0, nil),
            ("chapter 12", 12.0, nil),
            ("CHAPTER 12", 12.0, nil),
            ("Ch. 12", 12.0, nil),
            ("Ch.12", 12.0, nil),
            ("ch 12", 12.0, nil),
            ("Chapter 012", 12.0, nil),
            ("Ch. 12:", 12.0, nil),
            ("Chapter 12 -", 12.0, nil),
            ("Chapter 12.5", 12.5, nil),
            ("Chapter 12.50", 12.5, nil),
            ("Chapter 12", 12.5, "Chapter 12"),
            ("Vol. 3 Ch. 12", 12.0, "Vol. 3 Ch. 12"),
            ("Oneshot", 0.0, "Oneshot"),
            ("Chapter 0", 0.0, nil),
            ("Ch. 12: The Return", 12.0, "Ch. 12: The Return"),
            ("  The Return  ", 12.0, "The Return"),
            ("Chapter 1000", 1000.0, nil),
            ("Chapter 1,000", 1000.0, "Chapter 1,000"),
            ("Chapter 12.345", 12.345, nil),
        ] as [(String, Double, String?)])
    func title(title: String, number: Double, expected: String?) {
        #expect(ReadingFormat.title(title, chapter: number) == expected)
    }

    @Test(arguments: [
        (12.0, "12"),
        (12.5, "12.5"),
        (12.345, "12.345"),
        (0.0, "0"),
        (1000.0, "1000"),
        (1234.5, "1234.5"),
        (12.0001, "12"),
        (1234.567, "1234.57"),
    ])
    func number(value: Double, expected: String) {
        #expect(ReadingFormat.number(value) == expected)
    }

    @Test(arguments: [
        (
            ReaderSeparatorModel.Gap(from: 12, to: 12, count: 1), "Chapter 12 Unavailable",
            "12 unavailable", "Chapter 12 unavailable"
        ),
        (
            ReaderSeparatorModel.Gap(from: 12, to: 14, count: 3), "Chapters 12-14 Unavailable",
            "12-14 unavailable", "Chapters 12 to 14 unavailable"
        ),
        (
            ReaderSeparatorModel.Gap(from: 1000, to: 1099, count: 100),
            "Chapters 1000-1099 Unavailable", "1000-1099 unavailable",
            "Chapters 1000 to 1099 unavailable"
        ),
    ])
    func gapCopy(gap: ReaderSeparatorModel.Gap, title: String, summary: String, spoken: String) {
        #expect(gap.title == title)
        #expect(gap.summary == summary)
        #expect(gap.spoken == spoken)
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test
    func relativeDays() throws {
        let now = try #require(
            utc.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 9)))

        let today = ReadingFormat.dayLabel(for: 20_260_301, asOf: now, calendar: utc)
        let yesterday = ReadingFormat.dayLabel(for: 20_260_228, asOf: now, calendar: utc)

        #expect(today == "Today")
        #expect(yesterday == "Yesterday")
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
        let start = try #require(
            Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 10, hour: 12)))

        let span = ReadingFormat.span(from: start, to: start.addingTimeInterval(seconds))

        #expect(span == expected)
    }

    @Test
    func spanBackwards() {
        let start = Date(timeIntervalSince1970: 1_767_571_200)

        let span = ReadingFormat.span(from: start, to: start.addingTimeInterval(-60))

        #expect(span == "0 minutes")
    }

    @Test
    func olderDay() throws {
        let now = try #require(
            utc.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 9)))

        let label = ReadingFormat.dayLabel(for: 20_200_115, asOf: now, calendar: utc)

        #expect(!label.isEmpty)
        #expect(label != "Today")
        #expect(label != "Yesterday")
    }
}
