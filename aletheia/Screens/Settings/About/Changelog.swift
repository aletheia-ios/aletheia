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
            date: day(2026, 9, 5),
            notes: [
                .init(
                    kind: .changed,
                    text:
                        "Sources are no longer built into Aletheia. You add a source list, browse what it publishes, and install the ones you want - so a source can be fixed or added without waiting for an app update."
                ),
                .init(
                    kind: .added,
                    text:
                        "Source lists, under Settings > Source Lists. Adding one shows you who publishes it before anything is installed."
                ),
                .init(
                    kind: .added,
                    text:
                        "Each source shows where it came from, what it will contact, and its version. You can update it, roll it back to the previous version, or remove it."
                ),
                .init(
                    kind: .added,
                    text:
                        "Sources that need a server address or an API key ask for it on their own screen."
                ),
                .init(
                    kind: .added,
                    text:
                        "Backups now remember which sources your library used, so restoring on a new device tells you what to install and reconnects your series once you do."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Your library, reading progress and collections are untouched by any of this. A series whose source is not installed keeps everything and waits."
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
                        "Whole-page translation: in translation mode, tap the wand to find and translate every bubble on the page."
                ),
                .init(
                    kind: .added,
                    text:
                        "Wand needs a ~38 MB download (Settings > Translations). Works offline after that."
                ),
                .init(
                    kind: .added,
                    text:
                        "Wand sensitivity setting, in case it misses bubbles or grabs artwork."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Reorganised translation settings - engines, Apple languages and the wand are split out."
                ),
                .init(
                    kind: .changed,
                    text:
                        "Auto backups don't show a fixed time anymore since iOS decides when they run. A missed one runs next app launch."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Missed automatic backups weren't caught up."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Recommendation models getting stuck on pack not found."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Restart Now didn't do anything on the model changed prompt."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Done stayed greyed out when creating a collection from a series."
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
                        "Smart filters for collections. Set some conditions and matching series get added."
                ),
                .init(
                    kind: .added,
                    text:
                        "Smart filters can match on language. A collection can hold what has Japanese chapters, or what has both English and Japanese."
                ),
                .init(
                    kind: .added,
                    text:
                        "Smart filters can match on how long you have spent with a series, and how many sittings it took."
                ),
                .init(
                    kind: .added,
                    text:
                        "Collections can skip the chapter update check."
                ),
                .init(
                    kind: .added,
                    text: "Rename collections and edit descriptions in settings."),
                .init(
                    kind: .added,
                    text:
                        "New collection screen with search and A-Z index."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Fixed collection counts after removing a series."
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
                        "Search sources using any of a series' alt titles."
                ),
                .init(
                    kind: .added,
                    text: "Changelog in Settings (or tap the version)"),
                .init(kind: .changed, text: "Grid background on tabs."),
                .init(
                    kind: .fixed,
                    text:
                        "Searching from a recommendation jumped to the Search tab."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 1, 5),
            date: day(2026, 8, 30),
            notes: [
                .init(
                    kind: .added,
                    text:
                        "Search sources using any of a series' alt titles."
                ),
                .init(kind: .added, text: "Filter chapters by source, scanlator and language."),
                .init(
                    kind: .changed,
                    text: "Per-collection sort, set from the collection header."),
                .init(kind: .changed, text: "Collections can be reordered and removed in one place."),
                .init(kind: .changed, text: "Chapter controls moved into a filter sheet."),
                .init(
                    kind: .fixed,
                    text:
                        "Status and collection changes were slow to show up."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 1, 4),
            date: day(2026, 8, 29),
            notes: [
                .init(
                    kind: .added,
                    text:
                        "Chapter numbering and sort saved per series. Split chapters (3.1, 3.2 etc) can be shown, hidden or shown alone."
                )
            ]
        ),
        Release(
            version: DatabaseVersion(1, 1, 3),
            date: day(2026, 8, 24),
            notes: [
                .init(
                    kind: .fixed,
                    text:
                        "Library search returned no results."
                ),
                .init(
                    kind: .fixed,
                    text: "Tracker row showed Link before its search finished."),
                .init(
                    kind: .fixed, text: "The titles sheet saved on every tap instead of on Done."),
                .init(kind: .added, text: "Gear button in Sources for source settings."),
                .init(
                    kind: .changed, text: "Reworked the covers sheet around the selected cover."),
                .init(
                    kind: .changed,
                    text: "Reader source sheet always shows the current source."),
                .init(
                    kind: .changed, text: "Home: saved panels rail replaces the two shelves."),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 1, 2),
            date: day(2026, 8, 23),
            notes: [
                .init(
                    kind: .fixed,
                    text: "Adding a source to a series wiped chapter read state."),
                .init(
                    kind: .fixed,
                    text:
                        "Hero carousel used last opened instead of reading progress."
                ),
                .init(
                    kind: .fixed,
                    text:
                        "Collection hopper up chevron did nothing with no section above."
                ),
                .init(
                    kind: .changed,
                    text: "Unread badges are red now, easier to see on covers."),
                .init(
                    kind: .changed,
                    text: "Creating a collection captures the whole collection, with a preview."),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 1, 1),
            date: day(2026, 8, 23),
            notes: [
                .init(
                    kind: .added,
                    text: "Panel bookmarks, from the reader's context menu.")
            ]
        ),
        Release(
            version: DatabaseVersion(1, 1, 0),
            date: day(2026, 8, 23),
            notes: [
                .init(
                    kind: .added,
                    text: "Hide collections and sources, or lock them with Face ID.")
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 4),
            date: day(2026, 8, 23),
            notes: [
                .init(
                    kind: .fixed,
                    text:
                        "A collection named \"Uncategorised\" could shadow the library's own section."
                )
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 3),
            date: day(2026, 8, 20),
            notes: [
                .init(
                    kind: .added,
                    text:
                        "Orihime on-device recommendations. Download the pack, pick it in Settings."
                ),
                .init(kind: .added, text: "Reset Series option for stuck series."),
                .init(
                    kind: .changed,
                    text: "Recommendations are cached, and cleared after three days."),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 2),
            date: day(2026, 8, 18),
            notes: [
                .init(kind: .added, text: "Library backup, export and import."),
                .init(
                    kind: .added,
                    text:
                        "Migrate a series between sources, even from an uninstalled one."
                ),
                .init(
                    kind: .added, text: "Chapter-recency ordering and tri-state library filters."),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 1),
            date: day(2026, 8, 6),
            notes: [
                .init(kind: .changed, text: "Faster library and search queries.")
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 0),
            date: day(2026, 8, 6),
            notes: [
                .init(kind: .added, text: "Initial release.")
            ]
        ),
    ]

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
            ?? .distantPast
    }
}
