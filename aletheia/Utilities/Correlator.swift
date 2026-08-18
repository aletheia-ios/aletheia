//
//  Correlator.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import Foundation
import GRDB
import Observation

@MainActor
@Observable
final class Correlator {
    private let database: DatabaseClient
    private let sourceSlug: String

    @ObservationIgnored private var task: Task<Void, Never>?

    private(set) var matches: [String: SeriesMatch] = [:]

    init(sourceSlug: String, database: DatabaseClient) {
        self.sourceSlug = sourceSlug
        self.database = database
    }

    subscript(stub: SeriesStub) -> SeriesMatch? {
        matches[stub.slug]
    }

    func observe(_ stubs: [SeriesStub]) {
        task?.cancel()

        guard !stubs.isEmpty else {
            matches = [:]
            task = nil
            return
        }

        task = Task { [weak self] in
            guard let self else { return }
            for await correlated in stream(for: stubs) {
                self.matches = correlated
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func stream(for stubs: [SeriesStub]) -> AsyncStream<[String: SeriesMatch]> {
        let reader = database.reader
        let sourceSlug = sourceSlug

        return AsyncStream { continuation in
            let observation =
                ValueObservation
                .tracking { db in
                    let matched = try SeriesRecord.match(stubs, from: sourceSlug, in: db)
                    return Dictionary(
                        zip(stubs.map(\.slug), matched),
                        uniquingKeysWith: { first, _ in first }
                    )
                }
                .removeDuplicates()

            let cancellable = observation.start(
                in: reader,
                scheduling: .immediate,
                onError: { _ in continuation.finish() },
                onChange: { continuation.yield($0) }
            )

            continuation.onTermination = { _ in cancellable.cancel() }
        }
    }
}
