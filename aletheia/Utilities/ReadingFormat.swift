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

    private enum Seconds {
        static let hour: TimeInterval = 3_600
        static let day: TimeInterval = 86_400
        static let week: TimeInterval = day * 7
        static let month: TimeInterval = day * 30
        static let year: TimeInterval = day * 365
    }

    static func span(from start: Date, to end: Date) -> String {
        let seconds = end.timeIntervalSince(start)
        let field: Date.ComponentsFormatStyle.Field =
            switch seconds {
            case ..<Seconds.hour: .minute
            case ..<Seconds.day: .hour
            case ..<Seconds.week: .day
            case ..<Seconds.month: .week
            case ..<Seconds.year: .month
            default: .year
            }
        return (start..<max(start, end)).formatted(.components(style: .wide, fields: [field]))
    }

    private static let ordinals: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.numberStyle = .ordinal
        return formatter
    }()

    static func ordinal(_ value: Int) -> String {
        ordinals.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func chapter(_ number: Double) -> String {
        "Chapter \(Self.number(number))"
    }

    static func number(_ number: Double) -> String {
        let rounded = number.rounded()
        return abs(number - rounded) < 0.001
            ? String(Int(rounded))
            : String(format: "%g", number)
    }

    static func dayLabel(
        for key: Int, asOf now: Date = .now, calendar: Calendar = .current
    ) -> String {
        guard let date = ReadingStreak.date(from: key, in: calendar) else { return "" }
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: yesterday)
        {
            return "Yesterday"
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}
