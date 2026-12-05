//
//  CollectionRuleEditor.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

@Observable
final class EditableGroup: Identifiable {
    let id = UUID()
    var op: RuleOperator = .all
    var children: [EditableNode] = []

    init(_ rule: Rule?) {
        guard case .group(let group) = rule else { return }
        op = group.op
        children = group.children.map(EditableNode.init)
    }

    init(op: RuleOperator = .all) {
        self.op = op
    }

    func rule() -> Rule {
        .group(RuleGroup(op: op, children: children.map { $0.rule() }))
    }

    var sentence: String {
        let parts = children.map(\.sentence).filter { !$0.isEmpty }
        guard !parts.isEmpty else { return "" }

        let joined = parts.joined(separator: " \(op.joiner) ")
        return op == .none ? "not (\(joined))" : joined
    }

    var isEmpty: Bool {
        children.allSatisfy {
            if case .group(let nested) = $0 { return nested.isEmpty }
            return false
        }
    }
}

enum EditableNode: Identifiable {
    case group(EditableGroup)
    case condition(EditableCondition)

    init(_ rule: Rule) {
        switch rule {
        case .group: self = .group(EditableGroup(rule))
        case .condition(let condition): self = .condition(EditableCondition(condition))
        }
    }

    var id: UUID {
        switch self {
        case .group(let group): group.id
        case .condition(let condition): condition.id
        }
    }

    func rule() -> Rule {
        switch self {
        case .group(let group): group.rule()
        case .condition(let condition): .condition(condition.condition())
        }
    }

    var sentence: String {
        switch self {
        case .condition(let condition):
            condition.sentence

        case .group(let group):
            if group.isEmpty {
                ""
            } else if group.op == .none {
                group.sentence
            } else {
                "(\(group.sentence))"
            }
        }
    }
}

@Observable
final class EditableCondition: Identifiable {
    let id = UUID()
    var field: RuleField
    var comparator: RuleComparator
    var value: RuleValue

    init(_ condition: RuleCondition) {
        field = condition.field
        comparator = condition.comparator
        value = condition.value
    }

    init() {
        field = .status
        comparator = .is
        value = RuleField.status.value
    }

    func condition() -> RuleCondition {
        RuleCondition(field: field, comparator: comparator, value: value)
    }

    func adopt(field value: RuleField) {
        field = value

        if !value.comparators.contains(comparator) {
            comparator = value.comparators.first ?? .is
        }

        self.value = value.value
    }

    var typesValue: Bool {
        field.kind == .text || comparator.isNameMatch
    }

    var text: String {
        get {
            switch value {
            case .text(let raw), .reference(let raw), .choice(let raw): raw
            default: ""
            }
        }
        set {
            switch field.kind {
            case .text: value = .text(newValue)
            case .choice: value = .choice(newValue)
            default: value = .reference(newValue)
            }
        }
    }

    var number: Int {
        get {
            switch value {
            case .number(let raw), .days(let raw): raw
            default: 0
            }
        }
        set {
            value = field.kind == .date ? .days(newValue) : .number(newValue)
        }
    }

    var flag: Bool {
        get {
            if case .flag(let raw) = value { return raw }
            return true
        }
        set { value = .flag(newValue) }
    }

    var date: Date {
        get {
            if case .date(let raw) = value { return raw }
            return .now
        }
        set { value = .date(newValue) }
    }

    var sentence: String {
        let subject = field.label.lowercased()

        switch value {
        case .number(let raw): return "\(subject) \(comparator.label) \(field.label(for: raw))"
        case .days(let raw): return "\(subject) \(comparator.label) \(raw) days"
        case .flag(let raw): return "\(subject) \(comparator.label) \(raw ? "yes" : "no")"
        case .date(let raw):
            return
                "\(subject) \(comparator.label) \(raw.formatted(date: .abbreviated, time: .omitted))"
        case .unknown: return "\(subject) is unsupported"
        default:
            return comparator.needsValue
                ? "\(subject) \(comparator.label) \(field.label(for: text))"
                : "\(subject) \(comparator.label)"
        }
    }
}

extension RuleOperator {
    var headline: String {
        switch self {
        case .all: "ALL OF"
        case .any: "ANY OF"
        case .none: "NONE OF"
        case .unknown: "UNSUPPORTED"
        }
    }

    var label: String {
        switch self {
        case .all: "All of the following"
        case .any: "Any of the following"
        case .none: "None of the following"
        case .unknown: "Unsupported"
        }
    }

    var joiner: String {
        switch self {
        case .all: "and"
        case .any, .none: "or"
        case .unknown: "?"
        }
    }

    func word(at index: Int) -> String? {
        switch self {
        case .all: index == 0 ? nil : "AND"
        case .any: index == 0 ? nil : "OR"
        case .none: "NOT"
        case .unknown: index == 0 ? nil : "?"
        }
    }
}

struct EditorRow: Identifiable {
    enum Kind {
        case group(EditableGroup, parent: EditableGroup?)
        case condition(EditableCondition, parent: EditableGroup)
    }

    let id: UUID
    let depth: Int
    let index: Int
    let kind: Kind

    static func flatten(_ group: EditableGroup, depth: Int, index: Int, parent: EditableGroup?)
        -> [EditorRow]
    {
        var result = [
            EditorRow(
                id: group.id, depth: depth, index: index, kind: .group(group, parent: parent))
        ]

        for (position, child) in group.children.enumerated() {
            switch child {
            case .condition(let condition):
                result.append(
                    EditorRow(
                        id: condition.id, depth: depth + 1, index: position,
                        kind: .condition(condition, parent: group)))

            case .group(let nested):
                result += flatten(nested, depth: depth + 1, index: position, parent: group)
            }
        }

        return result
    }
}

struct RuleIssue {
    let message: String
    let blocks: Bool
}

enum RuleValidation {
    static func issues(
        in root: EditableGroup, missing: Set<RuleResolver.Key> = [], names: [String: String] = [:]
    ) -> [UUID: RuleIssue] {
        var found: [UUID: RuleIssue] = [:]
        walk(root, depth: 0, into: &found)

        guard !missing.isEmpty else { return found }

        mark(root, missing: missing, names: names, into: &found)
        return found
    }

    private static func mark(
        _ group: EditableGroup, missing: Set<RuleResolver.Key>, names: [String: String],
        into found: inout [UUID: RuleIssue]
    ) {
        for child in group.children {
            switch child {
            case .group(let nested):
                mark(nested, missing: missing, names: names, into: &found)

            case .condition(let condition):
                guard let reference = condition.field.reference,
                    !condition.comparator.isNameMatch,
                    missing.contains(RuleResolver.Key(reference: reference, name: condition.text))
                else { continue }

                let name = condition.text
                found[condition.id] = RuleIssue(
                    message: reference == .source
                        ? "\(names[name] ?? name) is no longer installed."
                        : "\(name) is no longer in your library.",
                    blocks: true)
            }
        }
    }

    private static func walk(
        _ group: EditableGroup, depth: Int, into found: inout [UUID: RuleIssue]
    ) {
        if group.op == .unknown {
            found[group.id] = RuleIssue(
                message:
                    "This group's matching comes from a newer version of the app. Pick how it matches.",
                blocks: true)
        } else if group.children.isEmpty {
            found[group.id] = RuleIssue(
                message: depth == 0
                    ? "These filters have no conditions, so nothing would be added."
                    : "A group with no conditions inside it does nothing.",
                blocks: true)
        } else if group.children.count == 1, group.op != .none, redundant(group, depth: depth) {
            found[group.id] = RuleIssue(
                message: "This holds one item, so \(group.op.headline) has nothing to combine.",
                blocks: false)
        }

        for child in group.children {
            switch child {
            case .group(let nested):
                walk(nested, depth: depth + 1, into: &found)

            case .condition(let condition):
                if condition.field == .unknown || condition.comparator == .unknown
                    || condition.value == .unknown
                {
                    found[condition.id] = RuleIssue(
                        message: "This condition comes from a newer version of the app.",
                        blocks: true)
                } else if condition.comparator.needsValue, condition.typesValue,
                    condition.text.trimmingCharacters(in: .whitespaces).isEmpty
                {
                    found[condition.id] = RuleIssue(
                        message: "\(condition.field.label) has no text to match.", blocks: true)
                } else if condition.field.kind == .reference, !condition.comparator.isNameMatch,
                    condition.text.isEmpty
                {
                    found[condition.id] = RuleIssue(
                        message: "\(condition.field.label) has nothing picked.", blocks: true)
                }
            }
        }

        contradictions(in: group, into: &found)
    }

    private static func redundant(_ group: EditableGroup, depth: Int) -> Bool {
        guard depth == 0 else { return true }
        if case .group = group.children.first { return true }
        return false
    }

    private static func contradictions(
        in group: EditableGroup, into found: inout [UUID: RuleIssue]
    ) {
        guard group.op == .all else { return }

        let exact = group.children.compactMap { child -> EditableCondition? in
            guard case .condition(let condition) = child else { return nil }
            guard condition.field.kind == .choice, condition.field.isSingleValued,
                condition.comparator == .is
            else { return nil }
            return condition
        }

        for (_, sharing) in Dictionary(grouping: exact, by: \.field) where sharing.count > 1 {
            guard Set(sharing.map(\.text)).count > 1 else { continue }

            for condition in sharing {
                found[condition.id] = RuleIssue(
                    message: "\(condition.field.label) cannot be two things at once here.",
                    blocks: true)
            }
        }
    }
}
