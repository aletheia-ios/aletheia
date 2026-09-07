//
//  SourceFilter.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

enum SourceFilter: Codable, Sendable, Hashable {
    case text(id: String, name: String)
    case number(id: String, name: String)
    case select(id: String, name: String, options: [Option])
    case multiSelect(id: String, name: String, options: [Option], canExclude: Bool)

    enum Sensitivity: String, Codable, Sendable, Hashable {
        case none
        case suggestive
        case adult
    }

    struct Option: Codable, Sendable, Hashable, Identifiable {
        let id: String
        let name: String
        let sensitivity: Sensitivity

        init(id: String, name: String, sensitivity: Sensitivity = .none) {
            self.id = id
            self.name = name
            self.sensitivity = sensitivity
        }

        private enum CodingKeys: String, CodingKey {
            case id, name, sensitivity
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            name = try container.decode(String.self, forKey: .name)
            sensitivity =
                try container.decodeIfPresent(Sensitivity.self, forKey: .sensitivity) ?? .none
        }
    }

    struct Sort: Codable, Sendable, Hashable {
        let options: [Option]
        let defaultSort: String

        init(options: [Option], defaultSort: String) {
            self.options = options
            self.defaultSort = defaultSort
        }

        private enum CodingKeys: String, CodingKey {
            case options
            case defaultSort = "default"
        }
    }

    var id: String {
        switch self {
        case .text(let id, _), .number(let id, _), .select(let id, _, _),
            .multiSelect(let id, _, _, _):
            return id
        }
    }

    private enum CodingKeys: String, CodingKey {
        case kind, id, name, options, canExclude
    }

    private enum Kind: String, Codable {
        case text, number, select, multiSelect
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let name = try container.decode(String.self, forKey: .name)

        switch try container.decode(Kind.self, forKey: .kind) {
        case .text:
            self = .text(id: id, name: name)
        case .number:
            self = .number(id: id, name: name)
        case .select:
            self = .select(
                id: id, name: name,
                options: try container.decode([Option].self, forKey: .options))
        case .multiSelect:
            self = .multiSelect(
                id: id, name: name,
                options: try container.decode([Option].self, forKey: .options),
                canExclude: try container.decode(Bool.self, forKey: .canExclude))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)

        switch self {
        case .text(_, let name):
            try container.encode(Kind.text, forKey: .kind)
            try container.encode(name, forKey: .name)
        case .number(_, let name):
            try container.encode(Kind.number, forKey: .kind)
            try container.encode(name, forKey: .name)
        case .select(_, let name, let options):
            try container.encode(Kind.select, forKey: .kind)
            try container.encode(name, forKey: .name)
            try container.encode(options, forKey: .options)
        case .multiSelect(_, let name, let options, let canExclude):
            try container.encode(Kind.multiSelect, forKey: .kind)
            try container.encode(name, forKey: .name)
            try container.encode(options, forKey: .options)
            try container.encode(canExclude, forKey: .canExclude)
        }
    }
}

extension SourceFilter {
    var fingerprint: String {
        switch self {
        case .text(let id, let name):
            return "text:\(id):\(name)"
        case .number(let id, let name):
            return "number:\(id):\(name)"
        case .select(let id, let name, let options):
            return "select:\(id):\(name):\(options.fingerprint)"
        case .multiSelect(let id, let name, let options, let canExclude):
            return "multi:\(id):\(name):\(canExclude):\(options.fingerprint)"
        }
    }
}

extension SourceFilter.Sort {
    var fingerprint: String {
        "\(defaultSort):\(options.fingerprint)"
    }

    var defaultSelection: SortSelection {
        SortSelection(optionID: defaultSort)
    }
}

extension Array where Element == SourceFilter.Option {
    var fingerprint: String {
        map { "\($0.id)=\($0.name):\($0.sensitivity.fingerprint)" }.joined(separator: ",")
    }
}

extension SourceFilter.Sensitivity {
    var fingerprint: String {
        switch self {
        case .none: "n"
        case .suggestive: "s"
        case .adult: "a"
        }
    }
}
