//
//  RuleTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("Rule")
struct RuleTests {

    private func decode(_ json: String) throws -> Rule {
        try #require(Rule.decode(Data(json.utf8)))
    }

    private func object(_ rule: Rule) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: rule.encoded()) as? [String: Any])
    }

    private func condition(
        _ field: RuleField, _ comparator: RuleComparator, _ value: RuleValue
    ) -> Rule {
        .condition(RuleCondition(field: field, comparator: comparator, value: value))
    }

    @Test
    func roundTrip() throws {
        let rule = Rule.group(
            RuleGroup(
                op: .any,
                children: [
                    condition(.title, .contains, .text("solo")),
                    condition(.tag, .is, .reference("Action")),
                    condition(.status, .is, .choice("reading")),
                    condition(.unread, .atLeast, .number(3)),
                    condition(.addedDate, .within, .days(30)),
                    condition(
                        .lastReadDate, .before, .date(Date(timeIntervalSince1970: 1_000_000))),
                    condition(.downloaded, .is, .flag(false)),
                    .group(
                        RuleGroup(
                            op: .none, children: [condition(.synopsis, .endsWith, .text("x"))])),
                ]
            ))

        let decoded = try #require(Rule.decode(try rule.encoded()))

        #expect(decoded == rule)
        #expect(decoded.id != rule.id)
    }

    @Test
    func unknownField() throws {
        let rule = try decode(#"{"field":"mood","cmp":"is","value":{"choice":"happy"}}"#)

        guard case .condition(let condition) = rule else {
            Issue.record("expected a condition")
            return
        }
        #expect(condition.field == .unknown)
        #expect(!rule.isSatisfiable)
    }

    @Test
    func unknownComparator() throws {
        let rule = try decode(#"{"field":"title","cmp":"matches","value":{"text":"a"}}"#)

        guard case .condition(let condition) = rule else {
            Issue.record("expected a condition")
            return
        }
        #expect(condition.comparator == .unknown)
        #expect(!rule.isSatisfiable)
    }

    @Test
    func unknownValue() throws {
        let rule = try decode(#"{"field":"title","cmp":"contains","value":{"regex":"a.*"}}"#)

        guard case .condition(let condition) = rule else {
            Issue.record("expected a condition")
            return
        }
        #expect(condition.value == .unknown)
        #expect(!rule.isSatisfiable)

        let value = try #require(try object(rule)["value"] as? [String: Any])

        #expect(value.isEmpty)
    }

    @Test
    func unknownOperator() throws {
        let rule = try decode(
            #"{"op":"xor","children":[{"field":"title","cmp":"contains","value":{"text":"a"}}]}"#)

        guard case .group(let group) = rule else {
            Issue.record("expected a group")
            return
        }
        #expect(group.op == .unknown)
        #expect(group.children.count == 1)
        #expect(!rule.isSupported)
    }

    @Test
    func operatorOptions() {
        let options = RuleOperator.allCases

        #expect(options == [.all, .any, .none])
    }

    @Test(arguments: [
        #"{"field":"mood","cmp":"is","value":{"choice":"x"}}"#,
        #"{"field":"title","cmp":"matches","value":{"text":"x"}}"#,
        #"{"field":"title","cmp":"contains","value":{"regex":"x"}}"#,
        #"{"op":"xor","children":[{"field":"title","cmp":"contains","value":{"text":"x"}}]}"#,
    ])
    func unsupportedAnywhere(unknownPart: String) throws {
        let known = #"{"field":"title","cmp":"contains","value":{"text":"a"}}"#
        let json = #"{"op":"any","children":[\#(known),{"op":"all","children":[\#(unknownPart)]}]}"#

        let rule = try decode(json)

        #expect(!rule.isSupported)
    }

    @Test
    func supported() throws {
        let rule = try decode(
            #"{"op":"none","children":[{"field":"title","cmp":"contains","value":{"text":"a"}}]}"#)

        #expect(rule.isSupported)
    }

    @Test
    func garbage() {
        let results = [
            Rule.decode(nil),
            Rule.decode(Data("not json".utf8)),
            Rule.decode(Data(#"{"op":"all"}"#.utf8)),
            Rule.decode(Data("[1,2]".utf8)),
        ]

        #expect(results.allSatisfy { $0 == nil })
    }

    @Test
    func groupSatisfiable() {
        let dead = condition(.unknown, .is, .choice("x"))
        let live = condition(.title, .contains, .text("a"))

        let mixed = Rule.group(RuleGroup(op: .all, children: [dead, live])).isSatisfiable
        let allDead = Rule.group(RuleGroup(op: .all, children: [dead])).isSatisfiable
        let empty = Rule.group(RuleGroup(op: .all, children: [])).isSatisfiable
        let nested = Rule.group(RuleGroup(children: [.group(RuleGroup(children: [dead])), live]))
            .isSatisfiable

        #expect(mixed)
        #expect(!allDead)
        #expect(!empty)
        #expect(nested)
    }
}
