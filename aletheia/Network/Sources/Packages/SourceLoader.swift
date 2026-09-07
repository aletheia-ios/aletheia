//
//  SourceLoader.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation
import GRDB

struct SourceLoader: Sendable {
    let database: DatabaseClient
    let requester: AuthRequester
    let network: NetworkConfiguration
    let log: AppLog

    init(
        database: DatabaseClient, requester: AuthRequester, network: NetworkConfiguration,
        log: AppLog = .shared
    ) {
        self.database = database
        self.requester = requester
        self.network = network
        self.log = log
    }

    func load() -> [Source] {
        let stored = stored()

        return SourcePackage.installed(log: log).compactMap { package in
            do {
                return try RemoteSource(
                    package: package,
                    settings: values(for: package, stored: stored[package.slug] ?? [:]),
                    requester: requester,
                    network: network,
                    log: log
                )
            } catch {
                log.log(
                    "source '\(package.slug)' could not be loaded - \(error)", level: .error,
                    category: "sources")
                return nil
            }
        }
    }

    private func values(for package: SourcePackage, stored: SourceSettingValues)
        -> SourceSettingValues
    {
        var values: SourceSettingValues = [:]
        for setting in package.manifest.settings {
            if let fallback = setting.defaultValue { values[setting.id] = fallback }
        }

        values.merge(stored) { _, typed in typed }

        if let secrets = try? Keychain.sourceSettings.load(
            SourceSettingValues.self, account: package.slug)
        {
            values.merge(secrets) { _, secret in secret }
        }

        return values
    }

    private func stored() -> [String: SourceSettingValues] {
        let rows = (try? database.reader.read { db in try SourceSettingRecord.fetchAll(db) }) ?? []

        return rows.reduce(into: [:]) { grouped, row in
            grouped[row.sourceSlug, default: [:]][row.settingId] = row.value
        }
    }
}
