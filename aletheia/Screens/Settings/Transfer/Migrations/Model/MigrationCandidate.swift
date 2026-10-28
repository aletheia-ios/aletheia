//
//  MigrationCandidate.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import Foundation

struct MigrationCandidate: Identifiable, Sendable, Hashable {
    let sourceSlug: String
    let stub: SeriesStub

    var id: String { "\(sourceSlug):\(stub.slug)" }
    var title: String { stub.title }
    var cover: URL? { stub.cover }

    func matches(title entryTitle: String) -> Bool {
        title.compare(entryTitle, options: [.caseInsensitive, .diacriticInsensitive])
            == .orderedSame
    }
}

extension MigrationCandidate {
    struct Group: Identifiable, Sendable, Hashable {
        let slug: String
        let candidates: [MigrationCandidate]

        var id: String { slug }
    }

    static func grouped(_ candidates: [MigrationCandidate]) -> [Group] {
        Dictionary(grouping: candidates, by: \.sourceSlug)
            .map { Group(slug: $0.key, candidates: $0.value) }
            .sorted {
                $0.candidates.count == $1.candidates.count
                    ? $0.slug < $1.slug
                    : $0.candidates.count > $1.candidates.count
            }
    }
}
