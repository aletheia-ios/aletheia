//
//  SourceSettingsStore.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import GRDB

struct SourceSettingsStore: Sendable {
    let database: DatabaseClient
    let registry: Compositor.Registry
    let secrets: KeychainStore

    init(
        database: DatabaseClient,
        registry: Compositor.Registry,
        secrets: KeychainStore = Keychain.sourceSettings
    ) {
        self.database = database
        self.registry = registry
        self.secrets = secrets
    }

    static func missing(_ declared: [SourceSetting], in values: SourceSettingValues)
        -> [SourceSetting]
    {
        declared.filter { $0.isRequired && (values[$0.id]?.isEmpty ?? true) }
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

        if let stored = try? secrets.load(SourceSettingValues.self, account: slug) {
            values.merge(stored) { _, secret in secret }
        }

        return values
    }

    func save(_ values: SourceSettingValues, for slug: String, declared: [SourceSetting])
        async throws
    {
        let secretIds = Set(declared.filter(\.isSecret).map(\.id))
        var hidden: SourceSettingValues = [:]
        var plain: [SourceSettingRecord] = []

        for setting in declared {
            let value = values[setting.id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !value.isEmpty else { continue }

            if secretIds.contains(setting.id) {
                hidden[setting.id] = value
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

        if hidden.isEmpty {
            secrets.delete(account: slug)
        } else {
            try secrets.save(hidden, account: slug)
        }

        registry.reload()
    }
}
