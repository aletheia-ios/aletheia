//
//  ReadingFormat.swift
//  Aletheia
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

    static func sitting(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        guard seconds >= 60 else { return seconds == 1 ? "1 sec" : "\(seconds) secs" }

        let minutes = seconds / 60 % 60
        let hours = seconds / 3_600
        let mins = minutes == 1 ? "1 min" : "\(minutes) mins"
        guard hours > 0 else { return mins }

        let hrs = hours == 1 ? "1 hr" : "\(hours) hrs"
        return minutes == 0 ? hrs : "\(hrs) \(mins)"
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

    private static let sameNumberTolerance = 0.001

    private static let redundantTitle =
        #/^(?:chapter|ch\.?)?\s*0*(\d+(?:\.\d+)?)[\s:.\-–—]*$/#.ignoresCase()

    static func number(_ number: Double) -> String {
        let rounded = number.rounded()
        return abs(number - rounded) < sameNumberTolerance
            ? String(Int(rounded))
            : String(format: "%g", number)
    }

    static func title(_ title: String, chapter number: Double) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let match = trimmed.wholeMatch(of: Self.redundantTitle),
            let captured = Double(match.1),
            abs(captured - number) < sameNumberTolerance
        {
            return nil
        }
        return trimmed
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
