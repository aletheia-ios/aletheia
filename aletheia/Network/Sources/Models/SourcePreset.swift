//
//  SourcePreset.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

struct SourcePreset: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String?
    let order: Int
    var hidden: Bool
    let filters: [FilterSelection]
    let sort: SortSelection?

    let route: String?

    init(
        id: String,
        name: String,
        subtitle: String? = nil,
        order: Int,
        hidden: Bool = false,
        filters: [FilterSelection] = [],
        sort: SortSelection? = nil,
        route: String? = nil
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.order = order
        self.hidden = hidden
        self.filters = filters
        self.sort = sort
        self.route = route
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, subtitle, order, hidden, filters, sort, route
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)
        order = try container.decode(Int.self, forKey: .order)
        hidden = try container.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        filters = try container.decodeIfPresent([FilterSelection].self, forKey: .filters) ?? []
        sort = try container.decodeIfPresent(String.self, forKey: .sort).map {
            SortSelection(optionID: $0)
        }
        route = try container.decodeIfPresent(String.self, forKey: .route)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(subtitle, forKey: .subtitle)
        try container.encode(order, forKey: .order)
        try container.encode(hidden, forKey: .hidden)
        try container.encode(filters, forKey: .filters)
        try container.encodeIfPresent(sort?.optionID, forKey: .sort)
        try container.encodeIfPresent(route, forKey: .route)
    }

    func query(cursor: String? = nil) -> SearchQuery {
        SearchQuery(text: nil, filters: filters, sort: sort, cursor: cursor, route: route)
    }

    static func == (lhs: SourcePreset, rhs: SourcePreset) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
