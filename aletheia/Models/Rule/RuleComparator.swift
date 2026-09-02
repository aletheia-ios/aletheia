//
//  RuleComparator.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation

enum RuleComparator: String, Codable, CaseIterable, Hashable {
    case `is` = "is"
    case isNot = "isNot"

    case contains = "contains"
    case notContains = "notContains"
    case startsWith = "startsWith"
    case notStartsWith = "notStartsWith"
    case endsWith = "endsWith"
    case notEndsWith = "notEndsWith"

    case atLeast = "atLeast"
    case atMost = "atMost"

    case within = "within"
    case before = "before"
    case after = "after"
    case never = "never"

    case unknown = "unknown"

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = RuleComparator(rawValue: raw) ?? .unknown
    }

    var label: String {
        switch self {
        case .is: "is"
        case .isNot: "is not"
        case .contains: "contains"
        case .notContains: "does not contain"
        case .startsWith: "starts with"
        case .notStartsWith: "does not start with"
        case .endsWith: "ends with"
        case .notEndsWith: "does not end with"
        case .atLeast: "at least"
        case .atMost: "at most"
        case .within: "in the last"
        case .before: "before"
        case .after: "after"
        case .never: "never"
        case .unknown: "unsupported"
        }
    }

    var needsValue: Bool {
        self != .never && self != .unknown
    }

    var isNameMatch: Bool {
        switch self {
        case .contains, .notContains, .startsWith, .notStartsWith, .endsWith, .notEndsWith: true
        default: false
        }
    }

    var negated: Bool {
        switch self {
        case .isNot, .notContains, .notStartsWith, .notEndsWith: true
        default: false
        }
    }

    var positive: RuleComparator {
        switch self {
        case .isNot: .is
        case .notContains: .contains
        case .notStartsWith: .startsWith
        case .notEndsWith: .endsWith
        default: self
        }
    }
}
