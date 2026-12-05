//
//  OriginMarker.swift
//  Aletheia
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Foundation

enum OriginMarker {
    private static let length = 8
    private static let hostLength = 20
    private static let manual = "installed manually"

    struct Peer<ID: Hashable & Sendable>: Equatable, Sendable {
        let id: ID
        let name: String
        let sourceSlug: String?
        let seriesSlug: String
        let listHost: String?
    }

    static func make(slug: String, name: String, among names: [String]) -> String? {
        guard names.count(where: { $0 == name }) > 1 else { return nil }
        return slug.count <= length ? slug : slug.prefix(length) + "..."
    }

    static func markers<ID>(_ peers: [Peer<ID>]) -> [ID: String] {
        var result: [ID: String] = [:]

        for name in Set(peers.map(\.name)) {
            let indices = peers.indices.filter { peers[$0].name == name }
            guard indices.count > 1 else { continue }

            let group = indices.map { peers[$0] }
            let installs = installParts(group)
            let series = seriesParts(group)
            let captions = zip(installs, series).map { join($0, $1) }

            let rebuilt = captions.indices.map { i in
                captions.count(where: { $0 == captions[i] }) > 1
                    ? join(installs[i], group[i].seriesSlug)
                    : captions[i]
            }

            let numbered = rebuilt.indices.map { i -> String? in
                guard let caption = rebuilt[i] else { return nil }
                guard rebuilt.count(where: { $0 == caption }) > 1 else { return caption }
                return "\(caption) · \(rebuilt[...i].count(where: { $0 == caption }))"
            }

            for (offset, peer) in group.enumerated() {
                result[peer.id] = numbered[offset]
            }
        }

        return result
    }

    static func label(_ name: String, marker: String?) -> String {
        marker.map { "\(name) (\($0))" } ?? name
    }

    private static func join(_ parts: String?...) -> String? {
        let present = parts.compactMap { $0 }
        return present.isEmpty ? nil : present.joined(separator: " · ")
    }

    private static func installParts<ID>(_ group: [Peer<ID>]) -> [String?] {
        guard Set(group.map(\.sourceSlug)).count > 1 else { return group.map { _ in nil } }

        var parts: [String?] = group.map { hostPart($0.listHost) }
        let clashing = group.indices.filter { i in
            group.indices.contains { j in
                group[j].sourceSlug != group[i].sourceSlug && parts[j] == parts[i]
            }
        }
        for i in clashing {
            parts[i] = group[i].sourceSlug ?? parts[i]
        }
        return parts
    }

    private static func hostPart(_ host: String?) -> String {
        guard let host else { return manual }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return bare.count > hostLength ? String(bare.prefix(hostLength)) + "..." : bare
    }

    private static func seriesParts<ID>(_ group: [Peer<ID>]) -> [String?] {
        var parts = [String?](repeating: nil, count: group.count)

        for slug in Set(group.map(\.sourceSlug)) {
            let indices = group.indices.filter { group[$0].sourceSlug == slug }
            guard indices.count > 1 else { continue }

            let fragments = fragments(indices.map { group[$0].seriesSlug })
            for (offset, index) in indices.enumerated() {
                parts[index] = fragments[offset]
            }
        }
        return parts
    }

    private static func fragments(_ slugs: [String]) -> [String] {
        let forms: [(String) -> String] = [
            { String($0.prefix(length)) + "..." },
            { "..." + String($0.suffix(length)) },
            { $0 },
        ]

        for form in forms {
            let result = slugs.map { $0.count <= length ? $0 : form($0) }
            if Set(result).count == result.count { return result }
        }
        return slugs
    }
}
