//
//  CollectionRuleEditorTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Testing

@testable import Aletheia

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
        let root = EditableGroup(
            .group(RuleGroup(op: .all, children: [condition(field, comparator, value)])))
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

    @Test(arguments: [
        (
            RuleField.source, "moe.test.gone", ["moe.test.gone": "Gone Source"],
            "Gone Source is no longer installed."
        ),
        (.source, "moe.test.gone", [:], "moe.test.gone is no longer installed."),
        (.tag, "Action", ["Action": "Ignored"], "Action is no longer in your library."),
    ])
    func missingReference(field: RuleField, name: String, names: [String: String], expected: String)
        throws
    {
        let root = EditableGroup(
            .group(RuleGroup(op: .all, children: [condition(field, .is, .reference(name))])))
        let node = try #require(root.children.first)
        let reference = try #require(field.reference)

        let issues = RuleValidation.issues(
            in: root, missing: [RuleResolver.Key(reference: reference, name: name)], names: names)

        #expect(issues[node.id]?.message == expected)
        #expect(issues[node.id]?.blocks == true)
    }
}

@Suite("EditableCondition")
struct EditableConditionTests {

    @Test
    func statusSentence() {
        let condition = EditableCondition(
            RuleCondition(field: .status, comparator: .is, value: .choice("planning")))

        let sentence = condition.sentence

        #expect(sentence == "reading status is Want to Read")
    }
}
