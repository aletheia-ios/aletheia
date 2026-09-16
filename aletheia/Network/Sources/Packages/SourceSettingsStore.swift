//
//  SourceSettingsStore.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import GRDB

struct SourceSettingsStore: Sendable {
    let database: DatabaseClient
    let registry: Compositor.Registry

    init(database: DatabaseClient, registry: Compositor.Registry) {
        self.database = database
        self.registry = registry
    }

    func values(for slug: String, declared: [SourceSetting]) -> SourceSettingValues {
        var values: SourceSettingValues = [:]
        for setting in declared {
            if let fallback = setting.defaultValue { values[setting.id] = fallback }
        }

        let rows =
            (try? database.reader.read { db in
                try SourceSettingRecord
                    .filter(SourceSettingRecord.Columns.sourceSlug == slug)
                    .fetchAll(db)
            }) ?? []
        for row in rows { values[row.settingId] = row.value }

        if let secrets = try? Keychain.sourceSettings.load(
            SourceSettingValues.self, account: slug)
        {
            values.merge(secrets) { _, secret in secret }
        }

        return values
    }

    func save(_ values: SourceSettingValues, for slug: String, declared: [SourceSetting])
        async throws
    {
        let secretIds = Set(declared.filter(\.isSecret).map(\.id))
        var secrets: SourceSettingValues = [:]
        var plain: [SourceSettingRecord] = []

        for setting in declared {
            let value = values[setting.id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !value.isEmpty else { continue }

            if secretIds.contains(setting.id) {
                secrets[setting.id] = value
            } else {
                plain.append(
                    SourceSettingRecord(sourceSlug: slug, settingId: setting.id, value: value))
            }
        }

        let records = plain
        try await database.writer.write { db in
            _ =
                try SourceSettingRecord
                .filter(SourceSettingRecord.Columns.sourceSlug == slug)
                .deleteAll(db)

            for var record in records { try record.insert(db) }
        }

        if secrets.isEmpty {
            Keychain.sourceSettings.delete(account: slug)
        } else {
            try Keychain.sourceSettings.save(secrets, account: slug)
        }

        registry.reload()
    }
}
