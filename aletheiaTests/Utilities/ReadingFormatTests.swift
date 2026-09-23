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

    @Test
    func olderDay() {
        let label = ReadingFormat.dayLabel(for: 20_200_115)

        #expect(!label.isEmpty)
        #expect(label != "Today")
        #expect(label != "Yesterday")
    }
}
