//
//  PerformanceReportsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("PerformanceReports")
struct PerformanceReportsTests {

    private func report(
        _ version: String, day: Int, launch: Duration? = nil, frozen: Duration? = nil,
        peak: Int64? = nil, hitches: Double? = nil, timings: [String: Duration] = [:]
    ) -> PerformanceReport {
        let end = Date(timeIntervalSince1970: Double(day) * 86_400)
        return PerformanceReport(
            version: version, start: end.addingTimeInterval(-86_400), end: end, launch: launch,
            frozen: frozen, peakBytes: peak, hitchRatio: hitches, timings: timings)
    }

    @Test
    func histogram() {
        let buckets = [
            PerformanceReport.Bucket(start: 0, end: 0.5, count: 2),
            PerformanceReport.Bucket(start: 1, end: 2, count: 2),
        ]

        let total = PerformanceReport.total(buckets)
        let average = PerformanceReport.average(buckets)

        #expect(total == .milliseconds(3500))
        #expect(average == .milliseconds(875))
    }

    @Test
    func emptyHistogram() {
        #expect(
            PerformanceReport.total([PerformanceReport.Bucket(start: 0, end: 1, count: 0)]) == nil)
        #expect(PerformanceReport.average([]) == nil)
    }

    @Test
    func byVersion() {
        let reports = [
            report(
                "1.6.0", day: 1, launch: .milliseconds(400), frozen: .seconds(2), peak: 100,
                hitches: 1),
            report(
                "1.7.0", day: 3, launch: .milliseconds(900), frozen: .seconds(8), peak: 300,
                hitches: 3,
                timings: ["Home Ready": .milliseconds(600)]),
            report(
                "1.7.0", day: 2, launch: .milliseconds(700), frozen: .seconds(4), peak: 500,
                timings: ["Home Ready": .milliseconds(800)]),
        ]

        let summaries = PerformanceSummary.byVersion(reports)

        #expect(summaries.map(\.version) == ["1.7.0", "1.6.0"])
        #expect(summaries[0].reports == 2)
        #expect(summaries[0].launch == .milliseconds(800))
        #expect(summaries[0].frozen == .seconds(6))
        #expect(summaries[0].peakBytes == 500)
        #expect(summaries[0].hitchRatio == 3)
        #expect(summaries[0].timings == ["Home Ready": .milliseconds(700)])
        #expect(summaries[1].launch == .milliseconds(400))
    }

    @Test
    func roundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PerformanceReports(folder: folder)
        let saved = report(
            "1.7.0", day: 5, launch: .milliseconds(450),
            timings: ["Details Open": .milliseconds(120)])

        store.save(saved, raw: Data("{}".utf8))

        #expect(store.reports() == [saved])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).count == 2)
    }
}
