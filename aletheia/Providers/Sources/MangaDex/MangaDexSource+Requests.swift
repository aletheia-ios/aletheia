//
//  MangaDexSource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    static func url(_ path: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: api.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }

    static func order(_ sort: String) -> [URLQueryItem] {
        let parts = sort.split(separator: ":")
        guard parts.count == 2 else { return [] }
        return [.init(name: "order[\(parts[0])]", value: String(parts[1]))]
    }

    static func parameters(for filters: [FilterSelection]) -> [URLQueryItem] {
        filters.flatMap { filter -> [URLQueryItem] in
            switch filter {
            case .multiSelect("tags", let included, let excluded):
                return included.map { .init(name: "includedTags[]", value: $0) }
                    + excluded.map { .init(name: "excludedTags[]", value: $0) }

            case .multiSelect(let id, let included, _):
                return included.map { .init(name: "\(id)[]", value: $0) }
            case .number(let id, let value):
                return [.init(name: id, value: String(value))]
            case .select(let id, let optionID):
                return [.init(name: id, value: optionID)]
            case .text(let id, let value):
                return [.init(name: id, value: value)]
            }
        }
    }
}
