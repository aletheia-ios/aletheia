//
//  ChangelogTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Testing
import UIKit
@testable import aletheia

@Suite("Changelog")
struct ChangelogTests {

    @Test
    func newestIsCurrent() throws {
        let current = try #require(DatabaseVersion(marketing: Constants.App.version))

        let newest = try #require(Changelog.releases.first)

        #expect(newest.version == current)
    }

    @Test
    func newestFirst() {
        let versions = Changelog.releases.map(\.version)

        #expect(versions == versions.sorted(by: >))
        #expect(Set(versions.map(\.description)).count == versions.count)
    }

    @Test
    func uniqueNoteIDs() {
        for release in Changelog.releases {
            let ids = release.notes.map(\.id)

            #expect(Set(ids).count == ids.count, "duplicate note in \(release.version.number)")
        }
    }

    @Test
    func symbolsExist() {
        let notes = Changelog.releases.flatMap(\.notes)

        let missing = notes.filter { UIImage(systemName: $0.symbol) == nil }.map(\.symbol)

        #expect(missing.isEmpty, "unknown symbols: \(missing)")
    }
}
