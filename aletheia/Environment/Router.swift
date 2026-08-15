//
//  Router.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/8/2026.
//

import SwiftUI
import Observation

@Observable
final class Router {
    var tab: AppTab = .home

    private(set) var search: Search?

    struct Search: Equatable {
        let text: String
        let token: Int
    }

    func searchAllSources(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let next = Search(text: trimmed, token: (search?.token ?? 0) + 1)
        search = next
        tab = .search
        AppLog.shared.log("search all sources '\(trimmed)' token \(next.token)",
                          category: "router")
    }
}

extension EnvironmentValues {
    @Entry var router = Router()
}
