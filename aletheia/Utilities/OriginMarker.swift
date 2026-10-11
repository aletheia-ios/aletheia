//
//  OriginMarker.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Foundation

enum OriginMarker {
    private static let length = 8

    static func make(slug: String, name: String, among names: [String]) -> String? {
        guard names.count(where: { $0 == name }) > 1 else { return nil }
        return slug.count <= length ? slug : slug.prefix(length) + "..."
    }

    static func label(_ name: String, marker: String?) -> String {
        marker.map { "\(name) (\($0))" } ?? name
    }
}
