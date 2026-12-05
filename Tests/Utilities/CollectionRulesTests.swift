//
//  CollectionRulesTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("CollectionRules")
struct CollectionRulesTests {

    private func title(_ comparator: RuleComparator, _ text: String) -> Rule {
        .condition(RuleCondition(field: .title, comparator: comparator, value: .text(text)))
    }

    private let now = Date(timeIntervalSince1970: 1_767_571_200)

    private func matches(_ rule: Rule, in client: DatabaseClient) throws -> Set<SeriesRecord.ID> {
        try client.reader.read { [now] db in
            try CollectionRules.matches(rule, series: nil, asOf: now, in: db)
        }
    }

    private func members(of collection: CollectionRecord, in client: DatabaseClient) throws
        -> Set<SeriesRecord.ID>
    {
        try client.reader.read { db in
            try Set(
                SeriesCollectionRecord
                    .filter(SeriesCollectionRecord.Columns.collectionId == collection.id!)
                    .fetchAll(db)
                    .map(\.seriesId))
        }
    }

    @Test
    func noneGroup() throws {
        let client = try DatabaseClient(inMemory: ())
        let gamma = try client.writer.write { db in
            try Seed.series(title: "Alpha", in: db)
            try Seed.series(title: "Beta", in: db)
            return try Seed.series(title: "Gamma", in: db)
        }
        let rule = Rule.group(
            RuleGroup(op: .none, children: [title(.contains, "Alpha"), title(.contains, "Beta")]))

        let matched = try matches(rule, in: client)

        #expect(matched == [gamma.id!])
    }

    @Test
    func anyGroup() throws {
        let client = try DatabaseClient(inMemory: ())
        let (alpha, beta) = try client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            try Seed.series(title: "Gamma", in: db)
            return (alpha, beta)
        }
        let rule = Rule.group(
            RuleGroup(op: .any, children: [title(.contains, "Alpha"), title(.contains, "Beta")]))

        let matched = try matches(rule, in: client)

        #expect(matched == [alpha.id!, beta.id!])
    }

    @Test
    func emptyGroup() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in _ = try Seed.series(title: "Alpha", in: db) }

        let matched = try RuleOperator.allCases.map { op in
            try matches(.group(RuleGroup(op: op, children: [])), in: client)
        }

        #expect(matched.allSatisfy { $0.isEmpty })
    }

    @Test
    func escapesLike() throws {
        let client = try DatabaseClient(inMemory: ())
        let (percent, underscore) = try client.writer.write { db in
            try Seed.series(title: "1000 Days", in: db)
            let percent = try Seed.series(title: "100% Juice", in: db)
            try Seed.series(title: "A_B", in: db)
            let underscore = try Seed.series(title: "A_C", in: db)
            try Seed.series(title: "AxC", in: db)
            return (percent, underscore)
        }

        let contains = try matches(title(.contains, "100%"), in: client)
        let endsWith = try matches(title(.endsWith, "_C"), in: client)

        #expect(contains == [percent.id!])
        #expect(endsWith == [underscore.id!])
    }

    @Test
    func beforeExcludesNeverRead() throws {
        let client = try DatabaseClient(inMemory: ())
        let read = try client.writer.write { db in
            try Seed.series(title: "Never", in: db)
            return try Seed.series(
                title: "Read",
                configure: { $0.lastReadDate = Date(timeIntervalSince1970: 1_600_000_000) }, in: db)
        }
        let rule = Rule.condition(
            RuleCondition(
                field: .lastReadDate, comparator: .before,
                value: .date(Date(timeIntervalSince1970: 1_700_000_000))))

        let matched = try matches(rule, in: client)

        #expect(matched == [read.id!])
    }

    @Test
    func neverRead() throws {
        let client = try DatabaseClient(inMemory: ())
        let never = try client.writer.write { db in
            try Seed.series(title: "Read", configure: { [now] in $0.lastReadDate = now }, in: db)
            return try Seed.series(title: "Never", in: db)
        }
        let rule = Rule.condition(
            RuleCondition(
                field: .lastReadDate, comparator: .never, value: RuleField.lastReadDate.value))

        let matched = try matches(rule, in: client)

        #expect(matched == [never.id!])
    }

    private func checked(
        _ title: String, daysAgo: Double?, source: SourceRecord, in db: Database
    ) throws -> SeriesRecord {
        let series = try Seed.series(
            title: title, configure: { $0.lastFetchedDate = Date(timeIntervalSince1970: 0) }, in: db
        )
        if let daysAgo {
            var origin = try Seed.origin(title, series: series, source: source, in: db)
            origin.chaptersFetchedDate = now.addingTimeInterval(-daysAgo * 86_400)
            try origin.update(db)
        }
        return series
    }

    @Test
    func lastCheckedWithin() throws {
        let client = try DatabaseClient(inMemory: ())
        let recent = try client.writer.write { db in
            let source = try Seed.source(in: db)
            let recent = try checked("Recent", daysAgo: 1, source: source, in: db)
            _ = try checked("Stale", daysAgo: 30, source: source, in: db)
            _ = try checked("Never", daysAgo: nil, source: source, in: db)
            return recent
        }
        let rule = Rule.condition(
            RuleCondition(field: .lastCheckedDate, comparator: .within, value: .days(7)))

        let matched = try matches(rule, in: client)

        #expect(matched == [recent.id!])
    }

    @Test
    func lastCheckedNever() throws {
        let client = try DatabaseClient(inMemory: ())
        let never = try client.writer.write { db in
            let source = try Seed.source(in: db)
            _ = try checked("Recent", daysAgo: 1, source: source, in: db)
            return try checked("Never", daysAgo: nil, source: source, in: db)
        }
        let rule = Rule.condition(
            RuleCondition(
                field: .lastCheckedDate, comparator: .never, value: RuleField.lastCheckedDate.value)
        )

        let matched = try matches(rule, in: client)

        #expect(matched == [never.id!])
    }

    @Test
    func libraryOnly() throws {
        let client = try DatabaseClient(inMemory: ())
        try client.writer.write { db in
            _ = try Seed.series(title: "Alpha", inLibrary: false, in: db)
        }

        let matched = try matches(title(.contains, "Alpha"), in: client)

        #expect(matched.isEmpty)
    }

    @Test
    func reconcileInserts() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = title(.contains, "Alpha")
        let (alpha, smart, disabled) = try client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            try Seed.series(title: "Beta", in: db)
            let smart = try Seed.collection("Smart", rule: rule, in: db)
            let disabled = try Seed.collection("Off", rule: rule, ruleEnabled: false, in: db)
            return (alpha, smart, disabled)
        }

        let frozen = try client.writer.write { db in try CollectionRules.reconcile(in: db) }

        #expect(frozen.isEmpty)
        #expect(try members(of: smart, in: client) == [alpha.id!])
        #expect(try members(of: disabled, in: client).isEmpty)
    }

    @Test
    func reconcileKeepsHandAdded() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = title(.contains, "Alpha")
        let (alpha, beta, smart) = try client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            let smart = try Seed.collection("Smart", rule: rule, in: db)
            try Seed.member(beta, of: smart, in: db)
            return (alpha, beta, smart)
        }

        let orphans = try client.writer.write { db in
            try CollectionRules.reconcile(in: db)
            return try CollectionRules.orphans(smart.id!, in: db)
        }

        #expect(try members(of: smart, in: client) == [alpha.id!, beta.id!])
        #expect(orphans == [beta.id!])
    }

    @Test
    func reconcileScoped() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = title(.startsWith, "Alpha")
        let (second, smart) = try client.writer.write { db in
            try Seed.series(title: "Alpha One", in: db)
            let second = try Seed.series(title: "Alpha Two", in: db)
            let smart = try Seed.collection("Smart", rule: rule, in: db)
            return (second, smart)
        }

        try client.writer.write { db in
            _ = try CollectionRules.reconcile(series: second.id!, in: db)
        }

        #expect(try members(of: smart, in: client) == [second.id!])
    }

    @Test
    func rebuild() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = title(.contains, "Alpha")
        let (alpha, smart) = try client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            let beta = try Seed.series(title: "Beta", in: db)
            let smart = try Seed.collection("Smart", rule: rule, in: db)
            try Seed.member(beta, of: smart, in: db)
            return (alpha, smart)
        }

        let orphans = try client.writer.write { db in
            try CollectionRules.rebuild(smart.id!, in: db)
            return try CollectionRules.orphans(smart.id!, in: db)
        }

        #expect(try members(of: smart, in: client) == [alpha.id!])
        #expect(orphans.isEmpty)
    }

    @Test
    func unsupportedFreezes() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.group(
            RuleGroup(
                op: .any,
                children: [
                    title(.contains, "Alpha"),
                    .condition(
                        RuleCondition(field: .unknown, comparator: .is, value: .choice("x"))),
                ]))
        let smart = try client.writer.write { db in
            try Seed.series(title: "Alpha", in: db)
            return try Seed.collection("Smart", rule: rule, in: db)
        }

        let (frozen, failing) = try client.writer.write { db in
            (try CollectionRules.reconcile(in: db), try CollectionRules.failing(in: db))
        }

        #expect(frozen == [smart.id!])
        #expect(try members(of: smart, in: client).isEmpty)
        #expect(failing.map(\.id) == [smart.id!])
        #expect(failing.first?.unsupported == true)
        #expect(failing.first?.missing.isEmpty == true)
    }

    @Test
    func unsupportedRebuildKeepsMembers() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.condition(
            RuleCondition(field: .unknown, comparator: .is, value: .choice("x")))
        let (alpha, smart) = try client.writer.write { db in
            let alpha = try Seed.series(title: "Alpha", in: db)
            let smart = try Seed.collection("Smart", rule: rule, in: db)
            try Seed.member(alpha, of: smart, in: db)
            return (alpha, smart)
        }

        try client.writer.write { db in try CollectionRules.rebuild(smart.id!, in: db) }

        #expect(try members(of: smart, in: client) == [alpha.id!])
    }

    @Test
    func unresolvedFreezes() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.group(
            RuleGroup(
                op: .any,
                children: [
                    title(.contains, "Alpha"),
                    .condition(
                        RuleCondition(field: .tag, comparator: .is, value: .reference("Gone"))),
                ]))
        let smart = try client.writer.write { db in
            try Seed.series(title: "Alpha", in: db)
            return try Seed.collection("Smart", rule: rule, in: db)
        }

        let (frozen, failing) = try client.writer.write { db in
            (try CollectionRules.reconcile(in: db), try CollectionRules.failing(in: db))
        }

        #expect(frozen == [smart.id!])
        #expect(try members(of: smart, in: client).isEmpty)
        #expect(failing.map(\.id) == [smart.id!])
        #expect(failing.first?.missing == [RuleResolver.Key(reference: .tag, name: "Gone")])
    }

    @Test
    func tagReference() throws {
        let client = try DatabaseClient(inMemory: ())
        let tagged = try client.writer.write { db in
            let tagged = try Seed.series(title: "Alpha", in: db)
            try Seed.series(title: "Beta", in: db)
            try TagRecord.attach("Action", to: tagged.id!, in: db)
            return tagged
        }
        let rule = Rule.condition(
            RuleCondition(field: .tag, comparator: .is, value: .reference("action")))

        let matched = try matches(rule, in: client)

        #expect(matched == [tagged.id!])
    }
}
