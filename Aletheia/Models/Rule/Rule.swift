//
//  Rule.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation

indirect enum Rule: Identifiable, Codable, Equatable {
    case group(RuleGroup)
    case condition(RuleCondition)

    var id: UUID {
        switch self {
        case .group(let group): group.id
        case .condition(let condition): condition.id
        }
    }

    var isSatisfiable: Bool {
        switch self {
        case .condition(let condition): condition.isSatisfiable
        case .group(let group): group.children.contains(where: \.isSatisfiable)
        }
    }

    var isSupported: Bool {
        switch self {
        case .condition(let condition): condition.isSatisfiable
        case .group(let group): group.op != .unknown && group.children.allSatisfy(\.isSupported)
        }
    }
}

extension Rule {
    private enum Discriminator: String, CodingKey {
        case op
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Discriminator.self)

        if container.contains(.op) {
            self = .group(try RuleGroup(from: decoder))
        } else {
            self = .condition(try RuleCondition(from: decoder))
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .group(let group): try group.encode(to: encoder)
        case .condition(let condition): try condition.encode(to: encoder)
        }
    }
}

struct RuleGroup: Identifiable, Codable, Equatable {
    var id = UUID()
    var op: RuleOperator = .all
    var children: [Rule] = []

    private enum CodingKeys: String, CodingKey {
        case op
        case children
    }

    static func == (lhs: RuleGroup, rhs: RuleGroup) -> Bool {
        lhs.op == rhs.op && lhs.children == rhs.children
    }
}

enum RuleOperator: String, Codable, CaseIterable, Equatable {
    case all
    case any
    case none
    case unknown

    static let allCases: [RuleOperator] = [.all, .any, .none]

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = RuleOperator(rawValue: raw) ?? .unknown
    }
}

struct RuleCondition: Identifiable, Codable, Equatable {
    var id = UUID()
    var field: RuleField = .status
    var comparator: RuleComparator = .is
    var value: RuleValue = .choice(Status.reading.rawValue)

    private enum CodingKeys: String, CodingKey {
        case field
        case comparator = "cmp"
        case value
    }

    var isSatisfiable: Bool {
        field != .unknown && comparator != .unknown && value != .unknown
    }

    static func == (lhs: RuleCondition, rhs: RuleCondition) -> Bool {
        lhs.field == rhs.field && lhs.comparator == rhs.comparator && lhs.value == rhs.value
    }
}

enum RuleValue: Codable, Equatable {
    case text(String)
    case reference(String)
    case choice(String)
    case number(Int)
    case days(Int)
    case date(Date)
    case flag(Bool)
    case unknown

    private enum CodingKeys: String, CodingKey {
        case text
        case reference = "ref"
        case choice
        case number
        case days
        case date
        case flag
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let value = try container.decodeIfPresent(String.self, forKey: .text) {
            self = .text(value)
        } else if let value = try container.decodeIfPresent(String.self, forKey: .reference) {
            self = .reference(value)
        } else if let value = try container.decodeIfPresent(String.self, forKey: .choice) {
            self = .choice(value)
        } else if let value = try container.decodeIfPresent(Int.self, forKey: .number) {
            self = .number(value)
        } else if let value = try container.decodeIfPresent(Int.self, forKey: .days) {
            self = .days(value)
        } else if let value = try container.decodeIfPresent(Date.self, forKey: .date) {
            self = .date(value)
        } else if let value = try container.decodeIfPresent(Bool.self, forKey: .flag) {
            self = .flag(value)
        } else {
            self = .unknown
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .text(let value): try container.encode(value, forKey: .text)
        case .reference(let value): try container.encode(value, forKey: .reference)
        case .choice(let value): try container.encode(value, forKey: .choice)
        case .number(let value): try container.encode(value, forKey: .number)
        case .days(let value): try container.encode(value, forKey: .days)
        case .date(let value): try container.encode(value, forKey: .date)
        case .flag(let value): try container.encode(value, forKey: .flag)
        case .unknown: break
        }
    }
}

extension Rule {
    static func decode(_ data: Data?) -> Rule? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(Rule.self, from: data)
    }

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }
}
