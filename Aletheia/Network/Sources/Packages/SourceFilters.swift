//
//  SourceFilters.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/10/2026.
//

import Foundation
import Synchronization

final class SourceFilters: Sendable {
    private let url: URL?
    private let state: Mutex<[SourceFilter]?>

    init(_ filters: [SourceFilter]) {
        self.url = nil
        self.state = Mutex(filters)
    }

    init(contentsOf url: URL) {
        self.url = url
        self.state = Mutex(nil)
    }

    var loaded: [SourceFilter]? {
        state.withLock { $0 }
    }

    func load() throws -> [SourceFilter] {
        try state.withLock { cached in
            if let cached { return cached }
            guard let url else { return [] }
            let filters: [SourceFilter]
            do {
                filters = try JSONDecoder().decode([SourceFilter].self, from: Data(contentsOf: url))
            } catch {
                throw PackageError.badManifest(String(describing: error))
            }
            cached = filters
            return filters
        }
    }

    var all: [SourceFilter] {
        do {
            return try load()
        } catch {
            AppLog.shared.log(
                "filters unreadable at \(url?.path(percentEncoded: false) ?? "") - \(error)",
                level: .error, category: .sources)
            state.withLock { $0 = [] }
            return []
        }
    }

    @concurrent
    func prepared() async -> [SourceFilter] {
        all
    }
}

extension SourceFilters: Hashable {
    static func == (lhs: SourceFilters, rhs: SourceFilters) -> Bool {
        lhs === rhs || lhs.all == rhs.all
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(all)
    }
}
