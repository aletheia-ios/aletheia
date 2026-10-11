//
//  VisibilityGate.swift
//  aletheia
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

        func apply(_ seriesId: Int64, activity level: Visibility, insights blur: Visibility, excluded: Bool) {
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
