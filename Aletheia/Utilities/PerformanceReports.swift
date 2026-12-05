//
//  PerformanceReports.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import MetricKit
import ZIPFoundation

struct PerformanceReport: Codable, Equatable, Sendable {
    let version: String
    let start: Date
    let end: Date
    let launch: Duration?
    let frozen: Duration?
    let peakBytes: Int64?
    let hitchRatio: Double?
    let timings: [String: Duration]

    struct Bucket: Equatable, Sendable {
        let start: Double
        let end: Double
        let count: Int
    }

    static func total(_ buckets: [Bucket]) -> Duration? {
        guard buckets.contains(where: { $0.count > 0 }) else { return nil }
        return .seconds(buckets.reduce(0) { $0 + ($1.start + $1.end) / 2 * Double($1.count) })
    }

    static func average(_ buckets: [Bucket]) -> Duration? {
        let count = buckets.reduce(0) { $0 + $1.count }
        return total(buckets).map { $0 / count }
    }
}

extension PerformanceReport {
    init(_ payload: MXMetricPayload) {
        version = payload.latestApplicationVersion
        start = payload.timeStampBegin
        end = payload.timeStampEnd
        launch = payload.applicationLaunchMetrics.flatMap {
            Self.average(Self.buckets($0.histogrammedTimeToFirstDraw))
        }
        frozen = payload.applicationResponsivenessMetrics.map {
            Self.total(Self.buckets($0.histogrammedApplicationHangTime)) ?? .zero
        }
        peakBytes = payload.memoryMetrics.map {
            Int64($0.peakMemoryUsage.converted(to: .bytes).value)
        }
        hitchRatio = payload.animationMetrics?.scrollHitchTimeRatio.value
        timings = (payload.signpostMetrics ?? []).reduce(into: [:]) { timings, metric in
            guard let histogram = metric.signpostIntervalData?.histogrammedSignpostDuration,
                let average = Self.average(Self.buckets(histogram))
            else { return }
            timings[metric.signpostName] = average
        }
    }

    private static func buckets(_ histogram: MXHistogram<UnitDuration>) -> [Bucket] {
        histogram.bucketEnumerator.allObjects
            .compactMap { $0 as? MXHistogramBucket<UnitDuration> }
            .map {
                Bucket(
                    start: $0.bucketStart.converted(to: .seconds).value,
                    end: $0.bucketEnd.converted(to: .seconds).value,
                    count: $0.bucketCount)
            }
    }
}

struct PerformanceSummary: Identifiable, Equatable, Sendable {
    let version: String
    let reports: Int
    let latest: Date
    let launch: Duration?
    let frozen: Duration?
    let peakBytes: Int64?
    let hitchRatio: Double?
    let timings: [String: Duration]

    var id: String { version }

    static func byVersion(_ reports: [PerformanceReport]) -> [PerformanceSummary] {
        Dictionary(grouping: reports, by: \.version)
            .map { version, reports in
                let names = Set(reports.flatMap(\.timings.keys))
                let hitches = reports.compactMap(\.hitchRatio)
                return PerformanceSummary(
                    version: version,
                    reports: reports.count,
                    latest: reports.map(\.end).max() ?? .distantPast,
                    launch: mean(reports.compactMap(\.launch)),
                    frozen: mean(reports.compactMap(\.frozen)),
                    peakBytes: reports.compactMap(\.peakBytes).max(),
                    hitchRatio: hitches.isEmpty
                        ? nil : hitches.reduce(0, +) / Double(hitches.count),
                    timings: Dictionary(
                        uniqueKeysWithValues: names.compactMap { name in
                            mean(reports.compactMap { $0.timings[name] }).map { (name, $0) }
                        }))
            }
            .sorted { $0.latest > $1.latest }
    }

    private static func mean(_ values: [Duration]) -> Duration? {
        values.isEmpty ? nil : values.reduce(.zero, +) / values.count
    }
}

final class PerformanceReports: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = PerformanceReports()
    static let log = MXMetricManager.makeLogHandle(category: "Screens")

    private static let raw = ".metrickit.json"

    private let folder: URL

    init(folder: URL = Constants.Paths.performance) {
        self.folder = folder
        super.init()
    }

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for payload in payloads {
            save(PerformanceReport(payload), raw: payload.jsonRepresentation())
        }
    }

    func save(_ report: PerformanceReport, raw: Data) {
        let stamp = report.end.formatted(
            .iso8601.dateTimeSeparator(.standard).timeSeparator(.omitted))
        let name = "\(stamp)_\(report.version)"
        do {
            try JSONEncoder().encode(report).write(
                to: folder.appending(path: name + ".json"), options: .atomic)
            try raw.write(to: folder.appending(path: name + Self.raw), options: .atomic)
        } catch {
            AppLog.shared.log(
                "couldn't save a performance report - \(error)", level: .error, category: .app)
        }
    }

    func reports() -> [PerformanceReport] {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil)) ?? []
        return
            files
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.hasSuffix(Self.raw) }
            .compactMap {
                try? JSONDecoder().decode(PerformanceReport.self, from: Data(contentsOf: $0))
            }
    }

    func archive() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "Performance Reports.zip")
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.zipItem(at: folder, to: url)
        return url
    }
}
