//
//  V4PickedTests.swift
//  Tests
//
//  Created by Angelo Carasig on 10/11/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite(
    "V4Pack picked",
    .enabled(if: V4Reference.hasPackage, "needs a v4 export on disk"),
    .timeLimit(.minutes(15)))
struct V4PickedTests {
    private static let day: TimeInterval = 86_400

    @Test
    func storedRails() async throws {
        let ids = try await DatabaseQueue(path: V4Reference.catalogue.path(percentEncoded: false))
            .read {
                try Int64.fetchAll(
                    $0,
                    sql:
                        "SELECT id FROM series WHERE popularity_rank IS NOT NULL ORDER BY popularity_rank LIMIT 40"
                )
            }
        let now = Date(timeIntervalSince1970: 1_793_000_000)
        let library = ids.enumerated().map { index, id in
            LibrarySeries(
                id: Int64(index), mangaBaka: id, titles: [],
                added: now.addingTimeInterval(-90 * Self.day),
                reads: (0..<6).map { now.addingTimeInterval(-Double(index + $0 * 3) * Self.day) },
                hidden: false, inLibrary: true)
        }
        let cache = FileManager.default.temporaryDirectory.appending(path: "V4PickedTests")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: cache.appending(path: "picked-rails.json"))
        let pack = V4Pack(name: "v4", package: { V4Reference.package }, cache: { cache })

        let built = try await pack.picked(library, now: now).map(\.id)
        let reused = try await pack.picked(library, now: now).map(\.id)

        #expect(!built.isEmpty)
        #expect(reused == built)
        #expect(
            FileManager.default.fileExists(atPath: cache.appending(path: "picked-rails.json").path))
    }
}
