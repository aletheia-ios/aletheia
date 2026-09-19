//
//  TakeoverChoice.swift
//  aletheia
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation

struct TakeoverChoice: Equatable {
    var confirmed: Set<String> = []
    var migrating: Set<Int64> = []

    static func refused(in staged: SourceInstaller.Staged) -> [String] {
        staged.manifest.takeovers.compactMap {
            if case .refused(let slug) = $0 { return slug }
            return nil
        }
    }

    static func offered(in staged: SourceInstaller.Staged) -> [SourceManifest.Takeover] {
        staged.manifest.takeovers.filter {
            if case .refused = $0 { return false }
            return staged.adopting[$0.slug] != nil
        }
    }

    func candidates(
        for takeover: SourceManifest.Takeover, in staged: SourceInstaller.Staged
    ) -> [SourceInstaller.Staged.Candidate] {
        if case .needsConfirmation = takeover, !confirmed.contains(takeover.slug) { return [] }
        return staged.adopting[takeover.slug] ?? []
    }

    func picked(for takeover: SourceManifest.Takeover, in staged: SourceInstaller.Staged) -> Int {
        migrating.intersection(candidates(for: takeover, in: staged).map(\.seriesId)).count
    }

    mutating func toggle(confirming slug: String, in staged: SourceInstaller.Staged?) {
        if confirmed.contains(slug) {
            confirmed.remove(slug)
            for candidate in staged?.adopting[slug] ?? [] {
                migrating.remove(candidate.seriesId)
            }
        } else {
            confirmed.insert(slug)
        }
    }
}
