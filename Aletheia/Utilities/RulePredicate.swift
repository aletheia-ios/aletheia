//
//  RulePredicate.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation
import GRDB

enum RulePredicate {
    struct Joins: OptionSet {
        let rawValue: Int

        static let entry = Joins(rawValue: 1 << 0)
        static let richful = Joins(rawValue: 1 << 1)
    }

    struct Fragment {
        var sql: String
        var arguments: StatementArguments
        var joins: Joins = []
    }

    private enum Alias {
        static let series = "s"
        static let entry = "e"
        static let richful = "r"
    }

    private static let epoch = "'1970-01-01 00:00:00.000'"

    private static let matchesNothing = "0"

    static func build(
        _ rule: Rule, resolution: RuleResolver.Resolution, asOf now: Date = .now
    ) -> Fragment {
        switch rule {
        case .group(let group): self.group(group, resolution: resolution, asOf: now)
        case .condition(let condition): self.condition(condition, resolution: resolution, asOf: now)
        }
    }
}

extension RulePredicate {
    fileprivate static func group(
        _ group: RuleGroup, resolution: RuleResolver.Resolution, asOf now: Date
    ) -> Fragment {
        let parts = group.children.map { build($0, resolution: resolution, asOf: now) }

        guard !parts.isEmpty, group.op != .unknown else {
            return Fragment(sql: matchesNothing, arguments: [])
        }

        let joiner = group.op == .all ? " AND " : " OR "
        let joined = parts.map(\.sql).joined(separator: joiner)
        let arguments = parts.reduce(into: StatementArguments()) { $0 += $1.arguments }
        let joins = parts.reduce(into: Joins()) { $0.formUnion($1.joins) }

        return Fragment(
            sql: group.op == .none ? "NOT (\(joined))" : "(\(joined))",
            arguments: arguments,
            joins: joins
        )
    }
}

extension RulePredicate {
    fileprivate static func condition(
        _ condition: RuleCondition, resolution: RuleResolver.Resolution, asOf now: Date
    ) -> Fragment {
        guard condition.isSatisfiable else {
            return Fragment(sql: matchesNothing, arguments: [])
        }

        guard let fragment = positive(condition, resolution: resolution, asOf: now) else {
            return Fragment(sql: matchesNothing, arguments: [])
        }

        guard condition.comparator.negated else { return fragment }

        return Fragment(
            sql: "NOT (\(fragment.sql))",
            arguments: fragment.arguments,
            joins: fragment.joins
        )
    }

    private static func positive(
        _ condition: RuleCondition, resolution: RuleResolver.Resolution, asOf now: Date
    ) -> Fragment? {
        switch condition.field {
        case .title: text(condition, table: TitleRecord.self)
        case .synopsis: text(condition, table: MetadataRecord.self)

        case .status:
            choice(condition, column: "\(Alias.series).\(SeriesRecord.Columns.status.name)")
        case .publication:
            choice(
                condition,
                column:
                    "COALESCE(\(Alias.entry).\(EntryView.Columns.publication.name), '\(Publication.Unknown.rawValue)')",
                joins: .entry)
        case .rating:
            choice(
                condition,
                column:
                    "COALESCE(\(Alias.entry).\(EntryView.Columns.classification.name), '\(Classification.Unknown.rawValue)')",
                joins: .entry)

        case .tag: tag(condition, resolution: resolution)
        case .author: author(condition, resolution: resolution)
        case .scanlator: scanlator(condition, resolution: resolution)
        case .source: source(condition, resolution: resolution)
        case .collection: collection(condition, resolution: resolution)
        case .tracker: tracker(condition)
        case .language: language(condition)

        case .tracked: flag(condition, sql: existsTracker)
        case .downloaded: flag(condition, sql: existsDownload)

        case .unread:
            number(
                condition, column: "\(Alias.entry).\(EntryView.Columns.unreadCount.name)",
                joins: .entry)
        case .totalChapters:
            number(
                condition,
                column: "\(Alias.richful).\(RichfulEntryView.Columns.totalChapterCount.name)",
                joins: .richful)
        case .readChapters:
            number(
                condition,
                column: "\(Alias.richful).\(RichfulEntryView.Columns.readChapterCount.name)",
                joins: .richful)
        case .furthestChapter:
            number(
                condition,
                column:
                    "COALESCE(\(Alias.richful).\(RichfulEntryView.Columns.lastReadChapterNumber.name), 0)",
                joins: .richful)

        case .timeRead: number(condition, column: sessionMinutes)
        case .sessions: number(condition, column: sessionCount)

        case .addedDate:
            date(
                condition, column: "\(Alias.series).\(SeriesRecord.Columns.addedDate.name)",
                asOf: now)
        case .updatedDate:
            date(
                condition, column: "\(Alias.series).\(SeriesRecord.Columns.updatedDate.name)",
                asOf: now)
        case .lastReadDate:
            date(
                condition, column: "\(Alias.series).\(SeriesRecord.Columns.lastReadDate.name)",
                asOf: now)
        case .lastCheckedDate:
            date(
                condition,
                column: """
                    COALESCE((
                      SELECT MAX(o.\(OriginRecord.Columns.chaptersFetchedDate.name))
                      FROM \(OriginRecord.databaseTableName) o
                      WHERE o.\(OriginRecord.Columns.seriesId.name) = \(Alias.series).id
                    ), \(epoch))
                    """,
                asOf: now)
        case .chapterPublishedDate: published(condition, asOf: now)

        case .unknown: nil
        }
    }
}

extension RulePredicate {
    fileprivate static func text(_ condition: RuleCondition, table: any DatabaseRecord.Type)
        -> Fragment?
    {
        guard case .text(let raw) = condition.value else { return nil }

        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        let column =
            table == TitleRecord.self
            ? TitleRecord.Columns.value.name : MetadataRecord.Columns.synopsis.name

        let sql = """
            EXISTS (
              SELECT 1 FROM \(table.databaseTableName) x
              WHERE x.seriesId = \(Alias.series).id
                AND x.\(column) LIKE ? ESCAPE '\\'
            )
            """

        return Fragment(sql: sql, arguments: [pattern(trimmed, condition.comparator)])
    }
}

extension RulePredicate {
    fileprivate static func tag(_ condition: RuleCondition, resolution: RuleResolver.Resolution)
        -> Fragment?
    {
        let join = """
            SELECT 1
            FROM \(SeriesTagRecord.databaseTableName) st
            JOIN \(TagRecord.databaseTableName) t ON t.id = st.\(SeriesTagRecord.Columns.tagId.name)
            WHERE st.\(SeriesTagRecord.Columns.seriesId.name) = \(Alias.series).id
            """

        if condition.comparator.isNameMatch {
            return named(
                condition,
                sql:
                    "EXISTS (\(join) AND t.\(TagRecord.Columns.displayName.name) LIKE ? ESCAPE '\\')"
            )
        }

        return identified(
            condition, reference: .tag, resolution: resolution,
            sql:
                "EXISTS (\(join) AND COALESCE(t.\(TagRecord.Columns.canonicalId.name), t.id) = ?)")
    }

    fileprivate static func author(_ condition: RuleCondition, resolution: RuleResolver.Resolution)
        -> Fragment?
    {
        let base = """
            SELECT 1
            FROM \(SeriesAuthorRecord.databaseTableName) sa
            WHERE sa.\(SeriesAuthorRecord.Columns.seriesId.name) = \(Alias.series).id
            """

        if condition.comparator.isNameMatch {
            let sql = """
                EXISTS (
                  SELECT 1
                  FROM \(SeriesAuthorRecord.databaseTableName) sa
                  JOIN \(AuthorRecord.databaseTableName) a
                    ON a.id = sa.\(SeriesAuthorRecord.Columns.authorId.name)
                  WHERE sa.\(SeriesAuthorRecord.Columns.seriesId.name) = \(Alias.series).id
                    AND a.\(AuthorRecord.Columns.name.name) LIKE ? ESCAPE '\\'
                )
                """
            return named(condition, sql: sql)
        }

        return identified(
            condition, reference: .author, resolution: resolution,
            sql: "EXISTS (\(base) AND sa.\(SeriesAuthorRecord.Columns.authorId.name) = ?)")
    }

    fileprivate static func scanlator(
        _ condition: RuleCondition, resolution: RuleResolver.Resolution
    ) -> Fragment? {
        let base = """
            SELECT 1
            FROM \(OriginRecord.databaseTableName) o
            JOIN \(ChapterRecord.databaseTableName) c
              ON c.\(ChapterRecord.Columns.originId.name) = o.id
            WHERE o.\(OriginRecord.Columns.seriesId.name) = \(Alias.series).id
            """

        if condition.comparator.isNameMatch {
            let sql = """
                EXISTS (
                  \(base)
                    AND EXISTS (
                      SELECT 1 FROM \(ScanlatorRecord.databaseTableName) g
                      WHERE g.id = c.\(ChapterRecord.Columns.scanlatorId.name)
                        AND g.\(ScanlatorRecord.Columns.name.name) LIKE ? ESCAPE '\\'
                    )
                )
                """
            return named(condition, sql: sql)
        }

        return identified(
            condition, reference: .scanlator, resolution: resolution,
            sql: "EXISTS (\(base) AND c.\(ChapterRecord.Columns.scanlatorId.name) = ?)")
    }

    fileprivate static func source(_ condition: RuleCondition, resolution: RuleResolver.Resolution)
        -> Fragment?
    {
        let base = """
            SELECT 1
            FROM \(OriginRecord.databaseTableName) o
            WHERE o.\(OriginRecord.Columns.seriesId.name) = \(Alias.series).id
            """

        if condition.comparator.isNameMatch {
            let sql = """
                EXISTS (
                  \(base)
                    AND EXISTS (
                      SELECT 1 FROM \(SourceRecord.databaseTableName) src
                      WHERE src.id = o.\(OriginRecord.Columns.sourceId.name)
                        AND src.\(SourceRecord.Columns.name.name) LIKE ? ESCAPE '\\'
                    )
                )
                """
            return named(condition, sql: sql)
        }

        return identified(
            condition, reference: .source, resolution: resolution,
            sql: "EXISTS (\(base) AND o.\(OriginRecord.Columns.sourceId.name) = ?)")
    }

    fileprivate static func collection(
        _ condition: RuleCondition, resolution: RuleResolver.Resolution
    ) -> Fragment? {
        let base = """
            SELECT 1
            FROM \(SeriesCollectionRecord.databaseTableName) sc
            WHERE sc.\(SeriesCollectionRecord.Columns.seriesId.name) = \(Alias.series).id
            """

        if condition.comparator.isNameMatch {
            let sql = """
                EXISTS (
                  \(base)
                    AND EXISTS (
                      SELECT 1 FROM \(CollectionRecord.databaseTableName) col
                      WHERE col.id = sc.\(SeriesCollectionRecord.Columns.collectionId.name)
                        AND col.\(CollectionRecord.Columns.name.name) LIKE ? ESCAPE '\\'
                    )
                )
                """
            return named(condition, sql: sql)
        }

        return identified(
            condition, reference: .collection, resolution: resolution,
            sql: "EXISTS (\(base) AND sc.\(SeriesCollectionRecord.Columns.collectionId.name) = ?)")
    }

    fileprivate static func tracker(_ condition: RuleCondition) -> Fragment? {
        guard case .reference(let raw) = condition.value, !raw.isEmpty else { return nil }

        let sql = """
            EXISTS (
              SELECT 1 FROM \(SeriesTrackerRecord.databaseTableName) t
              WHERE t.\(SeriesTrackerRecord.Columns.seriesId.name) = \(Alias.series).id
                AND t.\(SeriesTrackerRecord.Columns.tracker.name) = ?
            )
            """

        return Fragment(sql: sql, arguments: [raw])
    }

    fileprivate static func language(_ condition: RuleCondition) -> Fragment? {
        guard case .choice(let raw) = condition.value, !raw.isEmpty else { return nil }

        let sql = """
            EXISTS (
              SELECT 1
              FROM \(OriginRecord.databaseTableName) o
              JOIN \(ChapterRecord.databaseTableName) c
                ON c.\(ChapterRecord.Columns.originId.name) = o.id
              WHERE o.\(OriginRecord.Columns.seriesId.name) = \(Alias.series).id
                AND c.\(ChapterRecord.Columns.language.name) = ?
            )
            """

        return Fragment(sql: sql, arguments: [raw])
    }

    private static func named(_ condition: RuleCondition, sql: String) -> Fragment? {
        guard case .reference(let raw) = condition.value else { return nil }

        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        return Fragment(sql: sql, arguments: [pattern(trimmed, condition.comparator)])
    }

    private static func identified(
        _ condition: RuleCondition,
        reference: RuleField.Reference,
        resolution: RuleResolver.Resolution,
        sql: String
    ) -> Fragment? {
        guard case .reference(let name) = condition.value,
            let id = resolution.id(for: reference, name: name)
        else { return nil }

        return Fragment(sql: sql, arguments: [id])
    }
}

extension RulePredicate {
    fileprivate static func choice(
        _ condition: RuleCondition, column: String, joins: Joins = []
    ) -> Fragment? {
        guard case .choice(let raw) = condition.value, !raw.isEmpty else { return nil }
        return Fragment(sql: "\(column) = ?", arguments: [raw], joins: joins)
    }

    fileprivate static func number(
        _ condition: RuleCondition, column: String, joins: Joins = []
    ) -> Fragment? {
        guard case .number(let value) = condition.value else { return nil }

        let op =
            switch condition.comparator {
            case .atLeast: ">="
            case .atMost: "<="
            default: "="
            }

        return Fragment(sql: "\(column) \(op) ?", arguments: [value], joins: joins)
    }

    private static var sessionMinutes: String {
        """
        (SELECT COALESCE(SUM(
           strftime('%s', rs.\(ReadingSessionRecord.Columns.endedDate.name))
           - strftime('%s', rs.\(ReadingSessionRecord.Columns.startedDate.name))
         ), 0) / 60
         FROM \(ReadingSessionRecord.databaseTableName) rs
         WHERE rs.\(ReadingSessionRecord.Columns.seriesId.name) = \(Alias.series).id)
        """
    }

    private static var sessionCount: String {
        """
        (SELECT COUNT(*)
         FROM \(ReadingSessionRecord.databaseTableName) rs
         WHERE rs.\(ReadingSessionRecord.Columns.seriesId.name) = \(Alias.series).id)
        """
    }

    fileprivate static func flag(_ condition: RuleCondition, sql: String) -> Fragment? {
        guard case .flag(let value) = condition.value else { return nil }
        return Fragment(sql: value ? sql : "NOT (\(sql))", arguments: [])
    }

    private static var existsTracker: String {
        """
        EXISTS (
          SELECT 1 FROM \(SeriesTrackerRecord.databaseTableName) t
          WHERE t.\(SeriesTrackerRecord.Columns.seriesId.name) = \(Alias.series).id
        )
        """
    }

    private static var existsDownload: String {
        """
        EXISTS (
          SELECT 1
          FROM \(OriginRecord.databaseTableName) o
          JOIN \(ChapterRecord.databaseTableName) c
            ON c.\(ChapterRecord.Columns.originId.name) = o.id
          WHERE o.\(OriginRecord.Columns.seriesId.name) = \(Alias.series).id
            AND c.\(ChapterRecord.Columns.path.name) IS NOT NULL
        )
        """
    }
}

extension RulePredicate {
    fileprivate static func date(_ condition: RuleCondition, column: String, asOf now: Date)
        -> Fragment?
    {
        switch condition.comparator {
        case .never:
            return Fragment(sql: "\(column) <= \(epoch)", arguments: [])

        case .within:
            guard case .days(let days) = condition.value else { return nil }
            return Fragment(sql: "\(column) > ?", arguments: [cutoff(days, asOf: now)])

        case .after:
            guard case .date(let value) = condition.value else { return nil }
            return Fragment(sql: "\(column) > ?", arguments: [value])

        case .before:
            guard case .date(let value) = condition.value else { return nil }
            return Fragment(sql: "(\(column) < ? AND \(column) > \(epoch))", arguments: [value])

        default:
            return nil
        }
    }

    fileprivate static func published(_ condition: RuleCondition, asOf now: Date) -> Fragment? {
        let sql = """
            EXISTS (
              SELECT 1
              FROM \(OriginRecord.databaseTableName) o
              JOIN \(ChapterRecord.databaseTableName) c
                ON c.\(ChapterRecord.Columns.originId.name) = o.id
              WHERE o.\(OriginRecord.Columns.seriesId.name) = \(Alias.series).id
                AND c.\(ChapterRecord.Columns.publishedDate.name) > ?
            )
            """

        switch condition.comparator {
        case .within:
            guard case .days(let days) = condition.value else { return nil }
            return Fragment(sql: sql, arguments: [cutoff(days, asOf: now)])

        case .after:
            guard case .date(let value) = condition.value else { return nil }
            return Fragment(sql: sql, arguments: [value])

        case .before:
            guard case .date(let value) = condition.value else { return nil }
            return Fragment(sql: "NOT (\(sql))", arguments: [value])

        default:
            return nil
        }
    }

    private static func cutoff(_ days: Int, asOf now: Date) -> Date {
        now.addingTimeInterval(-Double(days) * 86_400)
    }
}

extension RulePredicate {
    fileprivate static func escaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    fileprivate static func pattern(_ value: String, _ comparator: RuleComparator) -> String {
        let value = escaped(value)

        return switch comparator.positive {
        case .startsWith: "\(value)%"
        case .endsWith: "%\(value)"
        default: "%\(value)%"
        }
    }
}
