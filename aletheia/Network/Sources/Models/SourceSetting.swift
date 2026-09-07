//
//  SourceSetting.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

typealias SourceSettingValues = [String: String]

enum SourceSetting: Codable, Sendable, Hashable, Identifiable {
    case text(id: String, name: String, placeholder: String?, optional: Bool)
    case secret(id: String, name: String, optional: Bool)
    case toggle(id: String, name: String, default: Bool)
    case select(id: String, name: String, options: [SourceFilter.Option], default: String?)

    var id: String {
        switch self {
        case .text(let id, _, _, _), .secret(let id, _, _), .toggle(let id, _, _),
            .select(let id, _, _, _):
            return id
        }
    }

    var name: String {
        switch self {
        case .text(_, let name, _, _), .secret(_, let name, _), .toggle(_, let name, _),
            .select(_, let name, _, _):
            return name
        }
    }

    var isRequired: Bool {
        switch self {
        case .text(_, _, _, let optional), .secret(_, _, let optional): return !optional
        case .toggle, .select: return false
        }
    }

    var isSecret: Bool {
        if case .secret = self { return true }
        return false
    }

    var defaultValue: String? {
        switch self {
        case .toggle(_, _, let value): return value ? "true" : "false"
        case .select(_, _, _, let value): return value
        case .text, .secret: return nil
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type, id, name, placeholder, optional, options, `default`
    }

    private enum Kind: String, Codable {
        case text, secret, toggle, select
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let name = try container.decode(String.self, forKey: .name)
        let optional = try container.decodeIfPresent(Bool.self, forKey: .optional) ?? false

        switch try container.decode(Kind.self, forKey: .type) {
        case .text:
            self = .text(
                id: id, name: name,
                placeholder: try container.decodeIfPresent(String.self, forKey: .placeholder),
                optional: optional)

        case .secret:
            self = .secret(id: id, name: name, optional: optional)

        case .toggle:
            self = .toggle(
                id: id, name: name,
                default: try container.decodeIfPresent(Bool.self, forKey: .default) ?? false)

        case .select:
            self = .select(
                id: id, name: name,
                options: try container.decode([SourceFilter.Option].self, forKey: .options),
                default: try container.decodeIfPresent(String.self, forKey: .default))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)

        switch self {
        case .text(_, _, let placeholder, let optional):
            try container.encode(Kind.text, forKey: .type)
            try container.encodeIfPresent(placeholder, forKey: .placeholder)
            try container.encode(optional, forKey: .optional)

        case .secret(_, _, let optional):
            try container.encode(Kind.secret, forKey: .type)
            try container.encode(optional, forKey: .optional)

        case .toggle(_, _, let value):
            try container.encode(Kind.toggle, forKey: .type)
            try container.encode(value, forKey: .default)

        case .select(_, _, let options, let value):
            try container.encode(Kind.select, forKey: .type)
            try container.encode(options, forKey: .options)
            try container.encodeIfPresent(value, forKey: .default)
        }
    }
}
