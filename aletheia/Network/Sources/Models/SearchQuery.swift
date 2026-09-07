//
//  SearchQuery.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct SearchQuery: Codable, Sendable {
    var text: String?
    var filters: [FilterSelection]
    var sort: SortSelection?

    var cursor: String?

    var route: String?

    private enum CodingKeys: String, CodingKey {
        case text, filters, sort, cursor, route
    }

    init(
        text: String? = nil,
        filters: [FilterSelection] = [],
        sort: SortSelection? = nil,
        cursor: String? = nil,
        route: String? = nil
    ) {
        self.text = text
        self.filters = filters
        self.sort = sort
        self.cursor = cursor
        self.route = route
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        filters = try container.decodeIfPresent([FilterSelection].self, forKey: .filters) ?? []
        sort = try container.decodeIfPresent(String.self, forKey: .sort).map {
            SortSelection(optionID: $0)
        }
        cursor = try container.decodeIfPresent(String.self, forKey: .cursor)
        route = try container.decodeIfPresent(String.self, forKey: .route)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        try container.encode(filters, forKey: .filters)
        try container.encode(sort?.optionID, forKey: .sort)
        try container.encode(cursor, forKey: .cursor)
        try container.encode(route, forKey: .route)
    }
}

enum FilterSelection: Codable, Sendable, Hashable {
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

    private enum CodingKeys: String, CodingKey {
        case kind, id, value, optionID, included, excluded
    }

    private enum Kind: String, Codable {
        case text, number, select, multiSelect
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)

        switch try container.decode(Kind.self, forKey: .kind) {
        case .text:
            self = .text(id: id, value: try container.decode(String.self, forKey: .value))
        case .number:
            self = .number(id: id, value: try container.decode(Int.self, forKey: .value))
        case .select:
            self = .select(id: id, optionID: try container.decode(String.self, forKey: .optionID))
        case .multiSelect:
            self = .multiSelect(
                id: id,
                included: try container.decode([String].self, forKey: .included),
                excluded: try container.decode([String].self, forKey: .excluded))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)

        switch self {
        case .text(_, let value):
            try container.encode(Kind.text, forKey: .kind)
            try container.encode(value, forKey: .value)
        case .number(_, let value):
            try container.encode(Kind.number, forKey: .kind)
            try container.encode(value, forKey: .value)
        case .select(_, let optionID):
            try container.encode(Kind.select, forKey: .kind)
            try container.encode(optionID, forKey: .optionID)
        case .multiSelect(_, let included, let excluded):
            try container.encode(Kind.multiSelect, forKey: .kind)
            try container.encode(included, forKey: .included)
            try container.encode(excluded, forKey: .excluded)
        }
    }
}

struct SortSelection: Sendable, Hashable {
    let optionID: String
}
