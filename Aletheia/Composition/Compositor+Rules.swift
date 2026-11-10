//
//  Compositor+Rules.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation
import Observation

extension Compositor {
    @MainActor
    @Observable
    final class Rules {
        private(set) var frozen: Set<CollectionRecord.ID> = []

        nonisolated init() {}

        var count: Int { frozen.count }

        func isFrozen(_ id: CollectionRecord.ID) -> Bool {
            frozen.contains(id)
        }

        func replace(_ ids: Set<CollectionRecord.ID>) {
            guard frozen != ids else { return }
            frozen = ids
        }
    }
}
