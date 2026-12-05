//
//  VisibilityGate.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/10/2026.
//

import Foundation
import GRDB
import Tagged

enum VisibilityGate {
    struct Resolved: Equatable {
        var activity: [Int64: Visibility] = [:]
        var insights: Set<Int64> = []
        var recommendations: Set<Int64> = []

        func activity(_ seriesId: Int64) -> Visibility {
            activity[seriesId] ?? .shown
        }
    }

    static func resolve(in db: Database) throws -> Resolved {
        var activity: [Int64: Visibility] = [:]
        var insights: Set<Int64> = []
        var recommendations: Set<Int64> = []

        func apply(
            _ seriesId: Int64, activity level: Visibility, insights blur: Visibility, excluded: Bool
        ) {
            if level.rank > (activity[seriesId] ?? .shown).rank { activity[seriesId] = level }
            if blur.rank > 0 { insights.insert(seriesId) }
            if excluded { recommendations.insert(seriesId) }
        }

        let collections = Dictionary(
            uniqueKeysWithValues: try CollectionRecord.fetchAll(db).compactMap { row in
                row.id.map { ($0.rawValue, row) }
            })
        let members = try Row.fetchAll(
            db,
            sql: """
                SELECT \(SeriesCollectionRecord.Columns.seriesId.name) AS seriesId,
                       \(SeriesCollectionRecord.Columns.collectionId.name) AS ownerId
                FROM \(SeriesCollectionRecord.databaseTableName)
                """)
        for member in members {
            guard let collection = collections[member["ownerId"]] else { continue }
            apply(
                member["seriesId"],
                activity: collection.activityVisibility.resolved(collection.activityDefault),
                insights: collection.insightsVisibility.resolved(collection.insightsDefault),
                excluded: collection.hideFromRecommendations
            )
        }

        let sources = Dictionary(
            uniqueKeysWithValues: try SourceRecord.fetchAll(db).compactMap { row in
                row.id.map { ($0.rawValue, row) }
            })
        let origins = try Row.fetchAll(
            db,
            sql: """
                SELECT DISTINCT \(OriginRecord.Columns.seriesId.name) AS seriesId,
                       \(OriginRecord.Columns.sourceId.name) AS ownerId
                FROM \(OriginRecord.databaseTableName)
                WHERE \(OriginRecord.Columns.sourceId.name) IS NOT NULL
                """)
        for origin in origins {
            guard let source = sources[origin["ownerId"]] else { continue }
            apply(
                origin["seriesId"],
                activity: source.activityVisibility.resolved(source.activityDefault),
                insights: source.insightsVisibility.resolved(source.insightsDefault),
                excluded: source.hideFromRecommendations.resolved(source.recommendationsDefault)
                    == .hidden
            )
        }

        return Resolved(activity: activity, insights: insights, recommendations: recommendations)
    }
}

extension VisibilityGate {
    struct Concealed: Equatable, Sendable {
        var series: Set<Int64> = []
        var collections: [Int64: Set<CollectionRecord.ID>] = [:]
        var sources: [Int64: Set<SourceRecord.ID>] = [:]

        @MainActor
        func obscures(_ seriesId: Int64, privacy: Compositor.Privacy) -> Bool {
            guard series.contains(seriesId) else { return false }
            let collections = collections[seriesId] ?? []
            let sources = sources[seriesId] ?? []
            guard !collections.isEmpty || !sources.isEmpty else { return true }
            return !collections.allSatisfy(privacy.isUnlocked)
                || !sources.allSatisfy(privacy.isUnlocked)
        }
    }

    static func concealed(in db: Database, resolved: Resolved? = nil) throws -> Concealed {
        let activity = try (resolved ?? resolve(in: db)).activity
        var concealed = Concealed(
            series: Set(activity.keys).union(try CollectionGate.hiddenFromHome(in: db)))

        let collections = try Row.fetchAll(
            db,
            sql: """
                SELECT sc.\(SeriesCollectionRecord.Columns.seriesId.name) AS seriesId, c.id AS ownerId
                FROM \(SeriesCollectionRecord.databaseTableName) sc
                JOIN \(CollectionRecord.databaseTableName) c
                  ON c.id = sc.\(SeriesCollectionRecord.Columns.collectionId.name)
                WHERE c.\(CollectionRecord.Columns.requiresFaceId.name) = 1
                """)
        for row in collections {
            concealed.collections[row["seriesId"], default: []].insert(
                CollectionRecord.ID(rawValue: row["ownerId"]))
        }

        let sources = try Row.fetchAll(
            db,
            sql: """
                SELECT DISTINCT o.\(OriginRecord.Columns.seriesId.name) AS seriesId, s.id AS ownerId
                FROM \(OriginRecord.databaseTableName) o
                JOIN \(SourceRecord.databaseTableName) s ON s.id = o.\(OriginRecord.Columns.sourceId.name)
                WHERE s.\(SourceRecord.Columns.requiresFaceId.name) = 1
                """)
        for row in sources {
            concealed.sources[row["seriesId"], default: []].insert(
                SourceRecord.ID(rawValue: row["ownerId"]))
        }

        return concealed
    }
}
