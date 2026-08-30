//
//  AtsumaruSource+Requests.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    func fetch<Model: Decodable>(_ url: URL) async throws -> Model {
        try await network.get(url: url, headers: ["Referer": descriptor.referer.absoluteString])
    }

    static func api(_ path: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: URL(string: "https://atsu.moe/api")!.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }

    static func collection(_ items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: URL(string: "https://atsu.moe/collections/manga/documents/search")!,
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items
        return components.url!
    }

    static let stubFields =
        "id,title,poster,posterSmall,posterMedium,mbContentRating,isAdult"
    static let pornographic = "Pornographic"
    static let detailFields =
        "id,title,otherNames,synopsis,poster,posterMedium,status,isAdult,mbContentRating,tags,authors"

    static func documentURL(id: String) -> URL {
        collection([
            .init(name: "q", value: "*"),
            .init(name: "query_by", value: "title"),
            .init(name: "filter_by", value: "id:=\(quoted(id))"),
            .init(name: "include_fields", value: detailFields),
            .init(name: "per_page", value: "1"),
        ])
    }

    static func searchURL(
        _ query: SearchQuery, sort: SortSelection?, fields: String, gateOpen: Bool
    ) -> URL {
        var items: [URLQueryItem] = [
            .init(name: "q", value: query.text?.isEmpty == false ? query.text! : "*"),
            .init(name: "query_by", value: queryFields),
            .init(name: "query_by_weights", value: queryWeights),
            .init(name: "include_fields", value: fields),
            .init(name: "per_page", value: String(window)),
            .init(name: "page", value: String(max(1, query.page))),
        ]

        if let sort = sort?.optionID, !sort.isEmpty {
            items.append(.init(name: "sort_by", value: sort))
        }

        var clauses = filters(query.filters)

        clauses.append("medium:!=\(quoted(novelMedium))")

        if !gateOpen, !query.filters.contains(where: { $0.id == "mbContentRating" }) {
            clauses.append("mbContentRating:!=\(quoted(pornographic))")
        }

        if !clauses.isEmpty {
            items.append(.init(name: "filter_by", value: clauses.joined(separator: " && ")))
        }

        return collection(items)
    }

    static func filters(_ selections: [FilterSelection]) -> [String] {
        selections.flatMap { selection -> [String] in
            switch selection {
            case .multiSelect(let id, let included, let excluded):
                var clauses = included.map { "\(id):=\(quoted($0))" }
                if !excluded.isEmpty {
                    clauses.append("\(id):!=[\(excluded.map(quoted).joined(separator: ","))]")
                }
                return clauses

            case .select(let id, let optionID):
                return ["\(id):=\(quoted(optionID))"]

            case .number(let id, let value):
                return ["\(id):=\(value)"]

            case .text(let id, let value):
                return value.isEmpty ? [] : ["\(id):=\(quoted(value))"]
            }
        }
    }

    static func quoted(_ value: String) -> String {
        "`\(value.replacingOccurrences(of: "`", with: ""))`"
    }

    static func asset(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("http") { return URL(string: path) }

        var bare = Substring(path)
        while bare.hasPrefix("/") { bare = bare.dropFirst() }
        if bare.hasPrefix("static/") { bare = bare.dropFirst("static/".count) }

        return cdn.appending(path: "static").appending(path: String(bare))
    }

    static func poster(_ path: String?) -> URL? {
        asset(path)
    }
}
