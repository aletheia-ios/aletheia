//
//  V4PackTests.swift
//  Tests
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite(
    "V4Pack parity",
    .enabled(if: V4Reference.isAvailable, "needs ml-models' v4 export and reference.json on disk"),
    .timeLimit(.minutes(15)))
struct V4PackTests {
    private static let overlapBar = 0.97
    private static let top = 20

    private struct Case: Decodable {
        let `case`: String
        let path: String
        let expected: [Int32]
        let raw: Raw

        struct Raw: Decodable {
            let titles: [String]
            let tags: [Tag]?
            let creators: [String]?
            let synopsis: String?
            let type: String?
            let rating: String?
            let status: String?
            let year: Int?
            let chapters: Int?
            let coverPath: String?

            enum CodingKeys: String, CodingKey {
                case titles, tags, creators, synopsis, type, rating, status, year, chapters
                case coverPath = "cover_path"
            }
        }

        struct Tag: Decodable {
            let name: String
        }

        var seed: V3Seed {
            V3Seed(
                titles: raw.titles,
                tags: raw.tags?.map(\.name) ?? [],
                creators: raw.creators ?? [],
                synopsis: raw.synopsis ?? "",
                type: raw.type.flatMap(CatalogType.init(rawValue:)) ?? .manga,
                classification: raw.rating == "suggestive" ? .Suggestive : .Safe,
                publication: V3Display.SeriesRow.publication(raw.status),
                year: raw.year,
                chapters: raw.chapters,
                cover: raw.coverPath.map { URL(fileURLWithPath: $0) })
        }
    }

    @Test
    func parity() async throws {
        let cases = try JSONDecoder().decode(
            [Case].self, from: Data(contentsOf: V4Reference.cases))
        let cache = FileManager.default.temporaryDirectory.appending(path: "V4PackTests-\(UUID())")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cache) }
        let pack = V4Pack(name: "v4", package: { V4Reference.package }, cache: { cache })

        var overlaps: [Double] = []
        var wrongPath: [String] = []
        for reference in cases {
            let prediction = try await pack.predict(reference.seed, ceiling: 1)
            if (reference.path == "matched") != (prediction.matched >= 0) {
                wrongPath.append(reference.case)
            }
            let expected = Set(reference.expected.prefix(Self.top))
            let got = Set(prediction.ids.prefix(Self.top))
            overlaps.append(
                Double(expected.intersection(got).count) / Double(max(expected.count, 1)))
        }

        let mean = overlaps.reduce(0, +) / Double(max(overlaps.count, 1))
        #expect(wrongPath.isEmpty, "path disagreed: \(wrongPath)")
        #expect(mean >= Self.overlapBar, "mean top-\(Self.top) overlap \(mean)")
    }
}
