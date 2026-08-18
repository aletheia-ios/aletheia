//
//  SourceFilter.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

enum SourceFilter: Sendable, Hashable {
    case text(id: String, name: String)
    case number(id: String, name: String)
    case select(id: String, name: String, options: [Option])
    case multiSelect(id: String, name: String, options: [Option], canExclude: Bool)

    enum Sensitivity: Sendable, Hashable {
        case none

        case suggestive

        case adult
    }

    struct Option: Sendable, Hashable, Identifiable {
        let id: String
        let name: String
        let sensitivity: Sensitivity

        init(id: String, name: String, sensitivity: Sensitivity = .none) {
            self.id = id
            self.name = name
            self.sensitivity = sensitivity
        }
    }

    struct Sort: Sendable, Hashable {
        let options: [Option]
        let defaultSort: String
    }
}

// MARK: - Stable fingerprint (deterministic; feeds SourceDescriptor.fingerprint)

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
