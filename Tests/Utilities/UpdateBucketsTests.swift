//
//  UpdateBucketsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("UpdateBuckets")
struct UpdateBucketsTests {

    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400
    private let monday = Date(timeIntervalSince1970: 1_767_571_200)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test
    func emptyWeek() {
        let buckets = UpdateBuckets.week(
            [], ending: monday.addingTimeInterval(15 * hour), calendar: calendar)

        #expect(buckets.count == 7)
        #expect(buckets.first?.start == monday.addingTimeInterval(-6 * day))
        #expect(buckets.last?.start == monday)
        #expect(buckets.allSatisfy { $0.count == 0 })
    }

    @Test
    func counts() {
        let dates = [
            monday.addingTimeInterval(1 * hour),
            monday.addingTimeInterval(23 * hour),
            monday.addingTimeInterval(-1 * hour),
            monday.addingTimeInterval(-7 * day),
            monday.addingTimeInterval(1 * day),
        ]

        let buckets = UpdateBuckets.week(dates, ending: monday, calendar: calendar)

        #expect(buckets.map(\.count) == [0, 0, 0, 0, 0, 1, 2])
    }
}
