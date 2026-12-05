//
//  RulePredicateTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Testing

@testable import Aletheia

@Suite("RulePredicate")
struct RulePredicateTests {

    private func joins(_ field: RuleField, _ value: RuleValue) -> RulePredicate.Joins {
        let rule = Rule.condition(RuleCondition(field: field, comparator: .is, value: value))
        return RulePredicate.build(rule, resolution: RuleResolver.Resolution()).joins
    }

    @Test
    func entryJoin() {
        let publication = joins(.publication, .choice(Publication.Ongoing.rawValue))
        let rating = joins(.rating, .choice(Classification.Safe.rawValue))

        #expect(publication.contains(.entry))
        #expect(rating.contains(.entry))
    }

    @Test
    func noJoin() {
        let results = [
            joins(.status, .choice(Status.reading.rawValue)),
            joins(.language, .choice(LanguageCode.english.rawValue)),
            joins(.tracked, .flag(true)),
        ]

        #expect(results.allSatisfy { $0.isEmpty })
    }

    @Test
    func groupJoins() {
        let rule = Rule.group(
            RuleGroup(
                op: .all,
                children: [
                    .condition(
                        RuleCondition(field: .status, comparator: .is, value: .choice("reading"))),
                    .condition(
                        RuleCondition(
                            field: .publication, comparator: .isNot, value: .choice("Ongoing"))),
                ]))

        let fragment = RulePredicate.build(rule, resolution: RuleResolver.Resolution())

        #expect(fragment.joins == .entry)
    }

    @Test
    func unsatisfiable() {
        let rule = Rule.condition(
            RuleCondition(field: .unknown, comparator: .is, value: .choice("x")))

        let fragment = RulePredicate.build(rule, resolution: RuleResolver.Resolution())

        #expect(fragment.sql == "0")
        #expect(fragment.arguments == StatementArguments())
    }

    @Test
    func unknownOperator() {
        let rule = Rule.group(
            RuleGroup(
                op: .unknown,
                children: [
                    .condition(
                        RuleCondition(field: .title, comparator: .contains, value: .text("a")))
                ]))

        let fragment = RulePredicate.build(rule, resolution: RuleResolver.Resolution())

        #expect(fragment.sql == "0")
        #expect(fragment.arguments == StatementArguments())
    }

    @Test
    func publicationExecutes() throws {
        let client = try DatabaseClient(inMemory: ())
        let series = try client.writer.write { db in try Seed.series(title: "Alpha", in: db) }
        let rule = Rule.condition(
            RuleCondition(field: .publication, comparator: .is, value: .choice("Unknown")))

        let matched = try client.reader.read { db in
            try CollectionRules.matches(rule, series: nil, in: db)
        }

        #expect(matched == [series.id!])
    }
}
