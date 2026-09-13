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

    func observe(_ stubs: [SeriesStub], immediate: Bool = true) {
        task?.cancel()

        guard !stubs.isEmpty else {
            matches = [:]
            task = nil
            return
        }

        task = Task { [weak self] in
            guard let self else { return }
            for await correlated in stream(for: stubs, immediate: immediate) {
                self.matches = correlated
            }
        }
    }

    func prime(_ stubs: [SeriesStub]) async {
        guard !stubs.isEmpty else { return }

        let reader = database.reader
        let sourceSlug = sourceSlug

        guard
            let matched = try? await reader.read({ db in
                try SeriesRecord.match(stubs, from: sourceSlug, in: db)
            })
        else { return }

        matches.merge(zip(stubs.map(\.slug), matched)) { _, new in new }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func stream(
        for stubs: [SeriesStub],
        immediate: Bool
    ) -> AsyncStream<[String: SeriesMatch]> {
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

            let cancellable: AnyDatabaseCancellable

            if immediate {
                cancellable = observation.start(
                    in: reader,
                    scheduling: .immediate,
                    onError: { _ in continuation.finish() },
                    onChange: { continuation.yield($0) }
                )
            } else {
                cancellable = observation.start(
                    in: reader,
                    scheduling: .async(onQueue: .main),
                    onError: { _ in continuation.finish() },
                    onChange: { continuation.yield($0) }
                )
            }

            continuation.onTermination = { _ in cancellable.cancel() }
        }
    }
}
