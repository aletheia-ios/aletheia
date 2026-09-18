//
//  SourceHomeViewModel.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation
import GRDB
import Observation

@MainActor
@Observable
final class SourceHomeViewModel {
    private let source: Source
    private let requester: AuthRequester
    private let database: DatabaseClient
    private let installer: SourceInstaller
    private let lists: SourceLists

    private(set) var heroEntries: [SeriesStub] = []
    private(set) var isLoadingHero = true

    private(set) var credentialCaptured: Date?
    private(set) var isRefreshingCredential = false

    var isAuthenticating: Bool { source.capabilities.contains(.authentication) }

    private enum Limit {
        static let heroCovers = 8
        static let presetSpread = 3
    }

    enum Provenance: Hashable {
        case list(String)
        case removedList(String)
        case file
    }

    private(set) var provenance: Provenance = .file

    private(set) var successor: String?
    private(set) var previousVersion: String?
    private(set) var update: SourceLists.Update?
    private(set) var isWorking = false
    var failure: Failure?

    init(
        source: Source, requester: AuthRequester, database: DatabaseClient,
        installer: SourceInstaller, lists: SourceLists
    ) {
        self.source = source
        self.requester = requester
        self.database = database
        self.installer = installer
        self.lists = lists
    }

    func loadPackage(listURL: URL?) async {
        let slug = source.descriptor.slug
        previousVersion = SourcePackage.previous(slug: slug)?.manifest.version
        update = try? await lists.updates().first { $0.entry.slug == slug }

        successor =
            try? await database.reader.read { db in
                try SourceClaimRecord
                    .filter(SourceClaimRecord.Columns.slug == slug)
                    .order(SourceClaimRecord.Columns.claimedDate.desc)
                    .fetchOne(db)?
                    .claimantSlug
            }

        guard let listURL else {
            provenance = .file
            return
        }

        let host = listURL.host() ?? listURL.absoluteString
        let known =
            (try? await database.reader.read { db in
                try SourceListRecord.filter(SourceListRecord.Columns.url == listURL).fetchOne(db)
            }) ?? nil

        provenance = known == nil ? .removedList(host) : .list(host)
    }

    func applyUpdate() async {
        guard let update, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }

        do {
            try await lists.update(update)
            self.update = nil
            previousVersion = SourcePackage.previous(slug: source.descriptor.slug)?.manifest.version
        } catch {
            AppLog.shared.log("source update failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Update Source")
        }
    }

    func revert() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }

        do {
            try await installer.revert(slug: source.descriptor.slug)
            previousVersion = SourcePackage.previous(slug: source.descriptor.slug)?.manifest.version
        } catch {
            AppLog.shared.log("source revert failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Revert Source")
        }
    }

    func loadCredential() async {
        guard isAuthenticating else { return }
        credentialCaptured = await requester.peek(slug: source.descriptor.slug)?.capturedDate
    }

    func refreshCredential() async {
        guard isAuthenticating, let auth = source as? any AuthenticatingSource,
            !isRefreshingCredential
        else { return }
        isRefreshingCredential = true
        defer { isRefreshingCredential = false }
        do {
            let credential = try await requester.forceRefresh(for: auth)
            credentialCaptured = credential.capturedDate
        } catch {
            AppLog.shared.log(
                "credential refresh failed for '\(source.descriptor.slug)' - \(error)",
                level: .error, category: .auth)
        }
    }

    func loadHero() async {
        guard heroEntries.isEmpty else { return }

        let presets = source.presets
            .filter { !$0.hidden }
            .sorted { $0.order < $1.order }
            .prefix(Limit.presetSpread)

        guard !presets.isEmpty else {
            isLoadingHero = false
            return
        }

        let source = source
        let pages = await withTaskGroup(of: [SeriesStub].self) { group in
            for preset in presets {
                group.addTask {
                    (try? await source.search(preset.query()))?.items ?? []
                }
            }
            var all: [SeriesStub] = []
            for await items in group { all.append(contentsOf: items) }
            return all
        }

        heroEntries = Self.sample(from: pages, seed: daySeed, count: Limit.heroCovers)
        isLoadingHero = false
    }

    private static func sample(from stubs: [SeriesStub], seed: UInt64, count: Int) -> [SeriesStub] {
        var seen = Set<String>()
        let unique = stubs.filter { $0.cover != nil && seen.insert($0.slug).inserted }

        var generator = SeededGenerator(seed: seed)
        return Array(unique.shuffled(using: &generator).prefix(count))
    }

    private var daySeed: UInt64 {
        let day = UInt64(Date().timeIntervalSince1970 / 86_400)
        return day ^ source.descriptor.slug.stableHash
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension String {
    fileprivate var stableHash: UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01B3
        }
        return hash
    }
}
