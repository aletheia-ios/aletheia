//
//  ReadingFormat.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation

enum ReadingFormat {
    static func duration(_ seconds: Int) -> String {
        guard seconds >= 60 else { return "\(max(0, seconds))s" }

        return Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes], width: .narrow, maximumUnitCount: 2)
        )
    }

    static func chapter(_ number: Double) -> String {
        let rounded = number.rounded()
        let value =
            abs(number - rounded) < 0.001
            ? String(Int(rounded))
            : String(format: "%g", number)
        return "Chapter \(value)"
    }

    static func dayLabel(for key: Int) -> String {
        guard let date = ReadingStreak.date(from: key) else { return "" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}
