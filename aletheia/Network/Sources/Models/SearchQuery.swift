//
//  SearchQuery.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct SearchQuery: Sendable {
    var text: String?
    var filters: [FilterSelection]
    var sort: SortSelection?
    var page: Int

    var route: String?
}

enum FilterSelection: Sendable, Hashable {
    case text(id: String, value: String)
    case number(id: String, value: Int)
    case select(id: String, optionID: String)
    case multiSelect(id: String, included: [String], excluded: [String])

    var id: String {
        switch self {
        case .text(let id, _), .number(let id, _), .select(let id, _), .multiSelect(let id, _, _):
            return id
        }
    }
}

struct SortSelection: Sendable, Hashable {
    let optionID: String
}
