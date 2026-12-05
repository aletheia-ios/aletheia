//
//  RuleResolverTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Tagged
import Testing

@testable import Aletheia

@Suite("RuleResolver")
struct RuleResolverTests {

    private func reference(
        _ field: RuleField, _ name: String, _ comparator: RuleComparator = .is
    ) -> Rule {
        .condition(RuleCondition(field: field, comparator: comparator, value: .reference(name)))
    }

    @Test
    func caseInsensitive() throws {
        let client = try DatabaseClient(inMemory: ())
        let (tag, author, collection) = try client.writer.write { db in
            let series = try Seed.series(title: "Alpha", in: db)
            let tag = try #require(try TagRecord.attach("Action", to: series.id!, in: db))
            let author = try #require(try AuthorRecord.attach("Oda", to: series.id!, in: db))
            let collection = try Seed.collection("Faves", in: db)
            return (tag, author, collection)
        }
        let rule = Rule.group(
            RuleGroup(children: [
                reference(.tag, "ACTION"), reference(.author, "oda"),
                reference(.collection, "faves"),
            ]))

        let resolution = try client.reader.read { db in try RuleResolver.resolve(rule, in: db) }

        #expect(resolution.isComplete)
        #expect(resolution.id(for: .tag, name: "ACTION") == tag.rawValue)
        #expect(resolution.id(for: .author, name: "oda") == author.rawValue)
        #expect(resolution.id(for: .collection, name: "faves") == collection.id!.rawValue)
    }

    @Test
    func sourceExact() throws {
        let client = try DatabaseClient(inMemory: ())
        let source = try client.writer.write { db in try Seed.source("moe.test.source", in: db) }

        let (hit, miss) = try client.reader.read { db in
            (
                try RuleResolver.resolve(reference(.source, "moe.test.source"), in: db),
                try RuleResolver.resolve(reference(.source, "MOE.TEST.SOURCE"), in: db)
            )
        }

        #expect(hit.id(for: .source, name: "moe.test.source") == source.id!.rawValue)
        #expect(miss.missing == [RuleResolver.Key(reference: .source, name: "MOE.TEST.SOURCE")])
    }

    @Test
    func noLookup() throws {
        let client = try DatabaseClient(inMemory: ())
        let rule = Rule.group(
            RuleGroup(children: [reference(.tag, "Gone", .contains), reference(.author, "")]))

        let resolution = try client.reader.read { db in try RuleResolver.resolve(rule, in: db) }

        #expect(resolution.isComplete)
    }
}
