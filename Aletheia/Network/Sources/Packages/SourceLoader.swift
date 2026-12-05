//
//  SourceLoader.swift
//  Aletheia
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

    func load(_ packages: [SourcePackage]? = nil) -> [Source] {
        let failures = AppLog.Failures()
        defer { failures.finish(category: .sources, log: log) }
        let stored = stored(failures: failures)

        return (packages ?? SourcePackage.installed(log: log, failureLog: failures)).compactMap {
            package in
            do {
                return try RemoteSource(
                    package: package,
                    settings: values(
                        for: package, stored: stored[package.slug] ?? [:], failures: failures),
                    requester: requester,
                    network: network,
                    log: log
                )
            } catch {
                failures.record(
                    "source '\(package.slug)' could not be loaded - \(error)", level: .error,
                    category: .sources, log: log)
                return nil
            }
        }
    }

    private func values(
        for package: SourcePackage, stored: SourceSettingValues, failures: AppLog.Failures
    )
        -> SourceSettingValues
    {
        var values: SourceSettingValues = [:]
        for setting in package.manifest.settings {
            if let fallback = setting.defaultValue { values[setting.id] = fallback }
        }

        values.merge(stored) { _, typed in typed }

        do {
            if let secrets = try Keychain.sourceSettings.load(
                SourceSettingValues.self, account: package.slug)
            {
                values.merge(secrets) { _, secret in secret }
            }
        } catch {
            failures.record(
                "source settings credential read failed - \(package.slug), \(error)",
                category: .sources, log: log)
        }

        return values
    }

    private func stored(failures: AppLog.Failures) -> [String: SourceSettingValues] {
        let rows: [SourceSettingRecord]
        do {
            rows = try database.reader.read { db in try SourceSettingRecord.fetchAll(db) }
        } catch {
            failures.record("source settings read failed - \(error)", category: .sources, log: log)
            return [:]
        }

        return rows.reduce(into: [:]) { grouped, row in
            grouped[row.sourceSlug, default: [:]][row.settingId] = row.value
        }
    }
}
