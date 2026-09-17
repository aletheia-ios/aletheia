//
//  Changelog.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

enum Changelog {
    enum Kind: String, Sendable {
        case added = "Added"
        case changed = "Changed"
        case fixed = "Fixed"
    }

    struct Note: Identifiable, Sendable {
        let kind: Kind
        let text: String

        var id: String { "\(kind.rawValue) \(text)" }
    }

    struct Release: Identifiable, Sendable {
        let version: DatabaseVersion
        let date: Date
        let notes: [Note]

        var id: String { version.description }
    }

    static let releases: [Release] = [
        Release(
            version: DatabaseVersion(1, 4, 0),
            date: day(2026, 9, 7),
            notes: [
                .init(
                    kind: .changed,
                    text:
                        "Sources now come from source lists, not app updates."
                ),
                .init(
                    kind: .added,
                    text:
                        "Each source shows who published it, what it connects to and its version. Update, roll back or remove it from there."
                ),
                .init(
                    kind: .added,
                    text:
                        "Sources can ask for a server URL or API key."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Backups remember your sources and relink series once they're reinstalled."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Series with a missing source keep their progress and collections."
                ),
                .init(
                    kind: .added,
                    text: "Fix title capitalisation."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 3, 0),
            date: day(2026, 9, 5),
            notes: [
                .init(
                    kind: .added,
                    text:
                        "Translate a whole page at once. Works offline after a ~38 MB download."
                ),
                .init(
                    kind: .added,
                    text:
                        "Bubble detection sensitivity setting."
                ),
                .init(
                    kind: .added,
                    text:
                        "Automatic backups to a folder. Missed ones run on next launch."
                ),
                .init(
                    kind: .added,
                    text:
                        "Progress ring while restoring."
                ),
                .init(
                    kind: .added,
                    text: "Filter library by author. Sort by reading language."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Reorganised settings."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Smart collections say when a rule breaks."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Restores dropping secondary sources and asking for Wi-Fi for no reason."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Fresh install sometimes failing on first launch."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Recommendation models stuck as unavailable after downloading."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Empty library after clearing search."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 2, 1),
            date: day(2026, 9, 2),
            notes: [
                .init(
                    kind: .added,
                    text:
                        "Smart collections. Set some rules (language, time read, sittings) and they fill themselves."
                ),
                .init(
                    kind: .added,
                    text:
                        "Collections can be renamed and given a description. New searchable collection screen."
                ),
                .init(
                    kind: .added,
                    text:
                        "Option to skip a collection in library refresh."
                ),
                .init(
                    kind: .added,
                    text:
                        "Mark/download/delete a range of chapters from the context menu."
                ),
                .init(
                    kind: .added,
                    text:
                        "Chapter comments, for sources that have them."
                ),
                .init(
                    kind: .added,
                    text:
                        "Draw around a bubble to translate it. Pick the service in settings."
                ),
                .init(
                    kind: .added,
                    text:
                        "Reader: preload setting, reload chapter, quick info sheet."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Backups now include reading history."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Last chapter not saved when leaving the reader."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Disabled sources still showing up in global search."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Page actions broken in paged mode."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 2, 0),
            date: day(2026, 8, 30),
            notes: [
                .init(
                    kind: .added,
                    text:
                        "Library export and restore. Can also rebuild from a tracker."
                ),
                .init(
                    kind: .added,
                    text:
                        "Migrate a series to another source, even if the old one is gone."
                ),
                .init(
                    kind: .added,
                    text:
                        "On-device recommendation models."
                ),
                .init(
                    kind: .added,
                    text:
                        "Refresh metadata by hand or in the background."
                ),
                .init(
                    kind: .added,
                    text:
                        "Hide collections and sources, or lock them behind Face ID."
                ),
                .init(
                    kind: .added,
                    text:
                        "Panel bookmarks."
                ),
                .init(
                    kind: .added,
                    text:
                        "Per-series chapter numbering and sort. Chapter filters for source/scanlator/language."
                ),
                .init(
                    kind: .added,
                    text:
                        "Search sources using any of a series' alt titles."
                ),
                .init(
                    kind: .changed,
                    text:
                        "New Home layout. Reading stats in Activity, storage per series in Downloads."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Reworked collection sorting and reordering."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Read state lost after adding a source to a series."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Library search returning nothing."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Home showing the wrong chapter as current."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Slow status/collection updates."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 0),
            date: day(2026, 8, 6),
            notes: [
                .init(kind: .added, text: "First release.")
            ]
        ),
    ]

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
            ?? .distantPast
    }
}
