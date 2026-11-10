//
//  GlobalSearch.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

struct GlobalSearch: Identifiable, Hashable {
    let text: String

    var id: String { text }

    init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        self.text = trimmed
    }
}
