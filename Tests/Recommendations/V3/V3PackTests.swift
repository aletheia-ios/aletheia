//
//  V3PackTests.swift
//  Tests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("V3Pack.shareWeights")
struct V3PackShareWeightsTests {
    private func layout(package bytes: Data, compiled: Data) throws -> (URL, URL, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "ShareWeights-\(UUID())")
        let package = root.appending(path: "v3.mlpackage")
        let model = root.appending(path: "x.mlmodelc")
        let source = package.appending(path: "Data/com.apple.CoreML/weights/weight.bin")
        let target = model.appending(path: "weights/weight.bin")
        for (url, data) in [(source, bytes), (target, compiled)] {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        return (root, package, model)
    }

    @Test
    func sharesIdentical() throws {
        let bytes = Data(repeating: 9, count: 8192)
        let (root, package, model) = try layout(package: bytes, compiled: bytes)
        defer { try? FileManager.default.removeItem(at: root) }

        try V3Pack.shareWeights(from: package, into: model)

        let weights = model.appending(path: "weights")
        #expect(try Data(contentsOf: weights.appending(path: "weight.bin")) == bytes)
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: weights.path(percentEncoded: false))
                == ["weight.bin"])
    }

    @Test
    func keepsDifferent() throws {
        let compiled = Data(repeating: 2, count: 8192)
        let (root, package, model) = try layout(
            package: Data(repeating: 1, count: 8192), compiled: compiled)
        defer { try? FileManager.default.removeItem(at: root) }

        try V3Pack.shareWeights(from: package, into: model)

        #expect(try Data(contentsOf: model.appending(path: "weights/weight.bin")) == compiled)
    }
}

@Suite(
    "V3Pack parity",
    .enabled(
        if: V3Reference.isAvailable
            && FileManager.default.fileExists(atPath: V3Reference.cases.path(percentEncoded: false)),
        "needs ml-models' v3i export and reference.json on disk"),
    .timeLimit(.minutes(15)))
struct V3PackTests {
    private static let overlapBar = 0.98
    private static let top = 20
    private static let knownTies: Set = ["catalogue 238479"]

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
                publication: Self.publication(raw.status),
                year: raw.year,
                chapters: raw.chapters,
                cover: raw.coverPath.map { URL(fileURLWithPath: $0) })
        }

        private static func publication(_ status: String?) -> Publication {
            switch status {
            case "releasing", "upcoming": .Ongoing
            case "completed": .Completed
            case "hiatus": .Hiatus
            case "cancelled": .Cancelled
            default: .Unknown
            }
        }
    }

    @Test
    func parity() async throws {
        let cases = try JSONDecoder().decode(
            [Case].self, from: Data(contentsOf: V3Reference.cases))
        let cache = FileManager.default.temporaryDirectory.appending(path: "V3PackTests-\(UUID())")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cache) }
        let pack = V3Pack(name: "v3.5", package: { V3Reference.package }, cache: { cache })

        var overlaps: [Double] = []
        var wrongPath: [String] = []
        for reference in cases {
            let prediction = try await pack.predict(reference.seed, ceiling: 1)
            if (reference.path == "matched") != (prediction.matched >= 0) {
                wrongPath.append(reference.case)
            }
            guard !Self.knownTies.contains(reference.case) else { continue }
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
