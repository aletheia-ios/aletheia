//
//  CollectionRuleEditorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing
@testable import aletheia

@Suite("RuleValidation")
struct RuleValidationTests {

    private func condition(_ field: RuleField, _ comparator: RuleComparator, _ value: RuleValue)
        -> Rule
    {
        .condition(RuleCondition(field: field, comparator: comparator, value: value))
    }

    @Test(arguments: [
            (RuleField.unknown, RuleComparator.is, RuleValue.choice("x")),
            (.title, .unknown, .text("x")),
            (.title, .contains, .unknown),
        ])
    func unknownCondition(field: RuleField, comparator: RuleComparator, value: RuleValue) throws {
        let root = EditableGroup(.group(RuleGroup(op: .all, children: [condition(field, comparator, value)])))
        let node = try #require(root.children.first)

        let issues = RuleValidation.issues(in: root)

        #expect(issues[node.id]?.blocks == true)
    }

    @Test
    func unknownOperator() {
        let root = EditableGroup(
            .group(RuleGroup(op: .unknown, children: [condition(.title, .contains, .text("a"))])))

        let issues = RuleValidation.issues(in: root)

        #expect(issues[root.id]?.blocks == true)
    }

    @Test
    func pickingOperatorClears() {
        let root = EditableGroup(
            .group(RuleGroup(op: .unknown, children: [condition(.title, .contains, .text("a"))])))

        root.op = .any

        #expect(!RuleValidation.issues(in: root).values.contains { $0.blocks })
    }
}
