//
//  ChangelogTests.swift
//  Tests
//
//  Created by Angelo Carasig on 3/10/2026.
//

import Testing
import UIKit

@testable import Aletheia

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
        let notes =
            Changelog.releases.flatMap(\.notes)
            + Changelog.revisions.flatMap(\.releases).flatMap(\.notes)

        let missing = notes.filter { UIImage(systemName: $0.symbol) == nil }.map(\.symbol)

        #expect(missing.isEmpty, "unknown symbols: \(missing)")
    }

    @Test
    func revisionsNewestFirst() {
        let numbers = Changelog.revisions.map(\.number)

        #expect(numbers == numbers.sorted(by: >))
        for revision in Changelog.revisions {
            let versions = revision.releases.map(\.version)
            #expect(versions == versions.sorted(by: >), "order in \(revision.id)")
            #expect(Set(versions.map(\.description)).count == versions.count)
        }
    }

    @Test
    func uniqueLabels() {
        let labels = Changelog.revisions.flatMap { revision in
            revision.releases.map(revision.label)
        }

        #expect(Set(labels).count == labels.count)
    }

    @Test(
        arguments: [
            ("1.7.7", "1.7.7", true, false),
            ("1.7.6", "1.7.7", true, true),
            ("1.7.8", "1.7.7", true, false),
            (nil, "1.7.7", true, true),
            (nil, "1.7.7", false, false),
            ("1.7.6", "1.7.7", false, false),
        ] as [(String?, String, Bool, Bool)]
    )
    func announces(stored: String?, current: String, hasLibrary: Bool, expected: Bool) {
        let result = Changelog.announces(stored: stored, current: current, hasLibrary: hasLibrary)

        #expect(result == expected)
    }

    @Test
    func uniqueRevisionNoteIDs() {
        for revision in Changelog.revisions {
            for release in revision.releases {
                let ids = release.notes.map(\.id)

                #expect(Set(ids).count == ids.count, "duplicate note in \(revision.label(release))")
            }
        }
    }
}
