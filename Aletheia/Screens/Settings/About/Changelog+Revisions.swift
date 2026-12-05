//
//  Changelog+Revisions.swift
//  Aletheia
//
//  Created by Angelo Carasig on 28/10/2026.
//

import Foundation

extension Changelog {
    struct Revision: Identifiable, Sendable {
        let number: Int
        let stack: String
        let started: Date
        let releases: [Release]

        var id: String { "r\(number)" }

        func label(_ release: Release) -> String {
            "\(id)-\(release.version.number)"
        }
    }

    static let revisions: [Revision] = [
        Revision(
            number: 5, stack: "Swift", started: day(2025, 8, 28),
            releases: [
                Release(
                    version: DatabaseVersion(1, 4, 1),
                    date: day(2026, 5, 10),
                    notes: [
                        .init(
                            kind: .fixed, symbol: "magnifyingglass", title: "Comix search",
                            text: "Fixed Comix search after their site change."
                        ),
                        .init(
                            kind: .fixed, symbol: "lock.open", title: "Comix requests",
                            text: "Comix requests work again."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 4, 0),
                    date: day(2026, 2, 2),
                    notes: [
                        .init(
                            kind: .added, symbol: "arrow.triangle.2.circlepath",
                            title: "Source updates",
                            text: "Sources and their search presets update in place."
                        ),
                        .init(
                            kind: .changed, symbol: "sparkles", title: "Sharper recommendations",
                            text:
                                "Better recommendations, and they refresh when details change."
                        ),
                        .init(
                            kind: .changed, symbol: "arrow.down.circle", title: "Download queue",
                            text: "Downloads show their queue, with smoother progress."
                        ),
                        .init(
                            kind: .changed, symbol: "house", title: "Faster Home",
                            text: "Home loads its sections as you reach them."
                        ),
                        .init(
                            kind: .fixed, symbol: "checkmark.circle", title: "New scanlators",
                            text:
                                "New scanlator uploads of a chapter you already read come in as read."
                        ),
                        .init(
                            kind: .fixed, symbol: "rectangle.on.rectangle",
                            title: "Flicker during updates",
                            text: "A series' page no longer flickers while its chapters update."
                        ),
                        .init(
                            kind: .fixed, symbol: "magnifyingglass", title: "Library search repair",
                            text: "Library search index gets rebuilt on launch if it breaks."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 3, 0),
                    date: day(2026, 1, 10),
                    notes: [
                        .init(
                            kind: .added, symbol: "ipad", title: "iPad",
                            text: "iPad layouts."
                        ),
                        .init(
                            kind: .changed, symbol: "app.badge", title: "New app icon",
                            text: "New icon."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 2, 0),
                    date: day(2026, 1, 6),
                    notes: [
                        .init(
                            kind: .added, symbol: "eye.slash", title: "Skip in updates",
                            text: "Leave chosen sources and collections out of chapter updates."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.clockwise", title: "Refresh anywhere",
                            text:
                                "Refresh a series' details, sources and similar titles from their own sections."
                        ),
                        .init(
                            kind: .changed, symbol: "rectangle.stack",
                            title: "Collection management",
                            text: "Collections are easier to create, edit and arrange."
                        ),
                        .init(
                            kind: .changed, symbol: "arrow.up.arrow.down", title: "Chapter sorting",
                            text: "Clearer sort options for a series' chapters."
                        ),
                        .init(
                            kind: .fixed, symbol: "number", title: "Unread counts",
                            text: "Unread counts show correctly when Library is filtered by status."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 9),
                    date: day(2025, 12, 31),
                    notes: [
                        .init(
                            kind: .added, symbol: "slider.horizontal.3", title: "Reader settings",
                            text: "Reader settings sheet (caching, prefetch, autosave progress)."
                        ),
                        .init(
                            kind: .added, symbol: "checklist", title: "Select in Library",
                            text:
                                "Select several series to add to or remove from a collection at once."
                        ),
                        .init(
                            kind: .added, symbol: "square.and.arrow.down", title: "Tracker details",
                            text: "Import a series' details from a linked tracker."
                        ),
                        .init(
                            kind: .changed, symbol: "link", title: "Progress across sources",
                            text: "Reading a chapter on one source marks it read on the others."
                        ),
                        .init(
                            kind: .changed, symbol: "photo.stack", title: "Covers",
                            text: "A redesigned cover picker."
                        ),
                        .init(
                            kind: .changed, symbol: "list.bullet.rectangle", title: "Tasks tab",
                            text: "Downloads move into a Tasks tab."
                        ),
                        .init(
                            kind: .fixed, symbol: "hand.tap", title: "Reader menus",
                            text: "Opening a menu in the reader no longer navigates away."
                        ),
                        .init(
                            kind: .fixed, symbol: "text.alignleft", title: "Synopsis",
                            text: "Synopses expand and collapse consistently."
                        ),
                        .init(
                            kind: .fixed, symbol: "bell", title: "Update notices",
                            text: "Tracker notices only appear when a tracker is linked."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 8),
                    date: day(2025, 12, 21),
                    notes: [
                        .init(
                            kind: .added, symbol: "cross.case", title: "Recovery",
                            text: "Move series whose source was removed onto another source."
                        ),
                        .init(
                            kind: .added, symbol: "clock.arrow.circlepath",
                            title: "Sessions in backups",
                            text: "Backups include your reading sessions."
                        ),
                        .init(
                            kind: .changed, symbol: "line.3.horizontal.decrease",
                            title: "Collection filters",
                            text: "Collections open with the same filters as Library."
                        ),
                        .init(
                            kind: .changed, symbol: "trash", title: "Removing a source",
                            text:
                                "Clearer choices when removing a source with series in the library."
                        ),
                        .init(
                            kind: .fixed, symbol: "flame", title: "Streaks",
                            text: "Reading streaks count correctly."
                        ),
                        .init(
                            kind: .fixed, symbol: "arrow.right.to.line",
                            title: "Jumping to a chapter",
                            text: "Jumping straight to a chapter opens the right one."
                        ),
                        .init(
                            kind: .fixed, symbol: "arrow.down.circle", title: "Stopping a download",
                            text: "Stopping a download stops only that chapter."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 7),
                    date: day(2025, 12, 18),
                    notes: [
                        .init(
                            kind: .added, symbol: "arrow.down.circle", title: "Downloads",
                            text: "Download chapters to read offline."
                        ),
                        .init(
                            kind: .added, symbol: "line.3.horizontal.decrease.circle",
                            title: "Quick filters",
                            text: "Library filters that include, exclude or ignore each option."
                        ),
                        .init(
                            kind: .added, symbol: "rectangle.stack.badge.plus",
                            title: "Add to collection",
                            text: "Add a series to a collection from anywhere it appears."
                        ),
                        .init(
                            kind: .changed, symbol: "sparkles", title: "Recommendations",
                            text: "Similar titles computed on device. Added a rediscover section."
                        ),
                        .init(
                            kind: .changed, symbol: "app.badge", title: "App icon",
                            text: "A new app icon, and image cache controls in Settings."
                        ),
                        .init(
                            kind: .fixed, symbol: "exclamationmark.circle",
                            title: "Adding a source",
                            text: "Adding another source to a series no longer shows a false error."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 6),
                    date: day(2025, 12, 12),
                    notes: [
                        .init(
                            kind: .added, symbol: "person.badge.key",
                            title: "AniList and MyAnimeList",
                            text: "Tracker sign in, progress syncs."
                        ),
                        .init(
                            kind: .added, symbol: "externaldrive", title: "Backup and restore",
                            text: "Save the library to a file and restore it later."
                        ),
                        .init(
                            kind: .added, symbol: "tag", title: "Library filters",
                            text: "Filter Library by tag and by source."
                        ),
                        .init(
                            kind: .added, symbol: "waveform", title: "Haptics",
                            text: "Taps and toggles answer with a light haptic."
                        ),
                        .init(
                            kind: .added, symbol: "books.vertical", title: "Comix",
                            text: "A new source."
                        ),
                        .init(
                            kind: .changed, symbol: "plus.rectangle.on.rectangle",
                            title: "Adding to Library",
                            text: "Add to Library is one sheet now."
                        ),
                        .init(
                            kind: .fixed, symbol: "hand.tap", title: "Long press in the reader",
                            text: "Long-pressing a page opens its menu instead of scrolling."
                        ),
                        .init(
                            kind: .fixed, symbol: "arrow.triangle.2.circlepath",
                            title: "Tracker progress",
                            text: "Trackers get your last read chapter, not the one you have open."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 5),
                    date: day(2025, 12, 5),
                    notes: [
                        .init(
                            kind: .added, symbol: "arrow.triangle.merge", title: "Merge series",
                            text: "Merge two entries for the same series into one."
                        ),
                        .init(
                            kind: .added, symbol: "square.grid.2x2", title: "Similar titles",
                            text:
                                "A series' page suggests similar titles, with a threshold you can set."
                        ),
                        .init(
                            kind: .added, symbol: "clock", title: "Reading history",
                            text: "A screen listing every reading session."
                        ),
                        .init(
                            kind: .added, symbol: "exclamationmark.triangle",
                            title: "Skipped chapters",
                            text: "The reader warns when the next chapter skips ahead."
                        ),
                        .init(
                            kind: .added, symbol: "pencil", title: "Edit details",
                            text: "Edit a series' title, synopsis and other details."
                        ),
                        .init(
                            kind: .added, symbol: "books.vertical", title: "Bato.to",
                            text: "A new source."
                        ),
                        .init(
                            kind: .changed, symbol: "square.grid.3x3", title: "Search results",
                            text: "Search results page through a grid with their own sort."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 4),
                    date: day(2025, 11, 30),
                    notes: [
                        .init(
                            kind: .fixed, symbol: "magnifyingglass", title: "Search loops",
                            text: "Search no longer repeats the same results."
                        ),
                        .init(
                            kind: .fixed, symbol: "exclamationmark.bubble", title: "Reader errors",
                            text: "Better error when a chapter fails to load."
                        ),
                        .init(
                            kind: .fixed, symbol: "book", title: "Chapter progress",
                            text: "Fixed progress not saving for series on two sources."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 3),
                    date: day(2025, 11, 11),
                    notes: [
                        .init(
                            kind: .added, symbol: "hand.tap", title: "Tap zones",
                            text: "Tap page edges to turn. Can show the zones."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.left", title: "Right to left",
                            text:
                                "Reading modes for right-to-left, left-to-right and vertical series."
                        ),
                        .init(
                            kind: .added, symbol: "pin", title: "Pin sources",
                            text: "Pin favourite sources to the top, or turn one off."
                        ),
                        .init(
                            kind: .changed, symbol: "text.book.closed", title: "Series and titles",
                            text: "Renamed things to series/titles everywhere."
                        ),
                        .init(
                            kind: .changed, symbol: "rectangle.portrait.on.rectangle.portrait",
                            title: "Chapter changes",
                            text: "A transition shows between chapters, and pages load ahead."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 2),
                    date: day(2025, 11, 4),
                    notes: [
                        .init(
                            kind: .added, symbol: "house", title: "Home",
                            text: "Home screen with reading stats."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.clockwise", title: "Chapter updates",
                            text: "Check for new chapters, with notifications."
                        ),
                        .init(
                            kind: .added, symbol: "play.circle", title: "Auto-scroll",
                            text: "The reader scrolls on its own at a speed you set."
                        ),
                        .init(
                            kind: .added, symbol: "checkmark.circle", title: "Select chapters",
                            text: "Select several chapters to mark at once."
                        ),
                        .init(
                            kind: .fixed, symbol: "photo", title: "Image loading",
                            text: "Covers and pages load faster."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 1),
                    date: day(2025, 10, 30),
                    notes: [
                        .init(
                            kind: .added, symbol: "book", title: "Reader",
                            text: "Continuous scroll reader. Saves progress."
                        ),
                        .init(
                            kind: .added, symbol: "photo.on.rectangle", title: "Choose a cover",
                            text: "Pick which cover a series shows."
                        ),
                        .init(
                            kind: .added, symbol: "person.2", title: "Scanlators",
                            text: "Order a series' sources and scanlators by preference."
                        ),
                        .init(
                            kind: .added, symbol: "clock.arrow.circlepath",
                            title: "Recent searches",
                            text: "Search remembers what you looked for."
                        ),
                        .init(
                            kind: .added, symbol: "number.circle", title: "Unread badges",
                            text: "Library shows how many chapters are unread."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 0),
                    date: day(2025, 10, 19),
                    notes: [
                        .init(
                            kind: .added, symbol: "books.vertical", title: "First release",
                            text: "MangaDex, WeebCentral and MangaPark, plus search presets."
                        ),
                        .init(
                            kind: .added, symbol: "books.vertical.fill", title: "Library",
                            text: "Add series to a library with filters, sorting and collections."
                        ),
                        .init(
                            kind: .added, symbol: "magnifyingglass", title: "Search every source",
                            text: "Search all sources at once, filtered by tag and language."
                        ),
                    ]
                ),
            ]
        ),
        Revision(
            number: 4, stack: "Swift", started: day(2025, 4, 18),
            releases: [
                Release(
                    version: DatabaseVersion(1, 0, 5),
                    date: day(2025, 6, 13),
                    notes: [
                        .init(
                            kind: .added, symbol: "arrow.down.circle", title: "Download in bulk",
                            text: "Download or delete many chapters at once."
                        ),
                        .init(
                            kind: .added, symbol: "list.number", title: "Source priority",
                            text: "Choose which source a series reads from first."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.up.arrow.down",
                            title: "Reorder collections",
                            text: "Drag collections into the order you want."
                        ),
                        .init(
                            kind: .changed, symbol: "magnifyingglass",
                            title: "Faster library search",
                            text: "Library search finds titles instantly."
                        ),
                        .init(
                            kind: .fixed, symbol: "hand.tap", title: "Double tap",
                            text: "Single and double taps no longer get in each other's way."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 4),
                    date: day(2025, 6, 8),
                    notes: [
                        .init(
                            kind: .added, symbol: "rectangle.stack", title: "Manage collections",
                            text:
                                "Create, rename and delete collections, and move series between them."
                        ),
                        .init(
                            kind: .fixed, symbol: "arrow.up.circle", title: "Updating the app",
                            text: "Updating from an older version keeps the library intact."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 3),
                    date: day(2025, 6, 5),
                    notes: [
                        .init(
                            kind: .added, symbol: "paintpalette", title: "Collections",
                            text: "Collections show as tabs, with colours and icons."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.clockwise", title: "Refresh",
                            text: "Pull to refresh a series for new chapters."
                        ),
                        .init(
                            kind: .added, symbol: "clock", title: "Sort by last read",
                            text: "Sort Library by what you read most recently."
                        ),
                        .init(
                            kind: .changed, symbol: "rectangle.grid.2x2", title: "Library",
                            text: "A new Library design with a header that stays put."
                        ),
                        .init(
                            kind: .fixed, symbol: "photo", title: "Thumbnails",
                            text: "Covers in grids use less memory."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 2),
                    date: day(2025, 6, 3),
                    notes: [
                        .init(
                            kind: .added, symbol: "checkmark.circle", title: "Mark a range",
                            text: "Mark a run of chapters read or unread."
                        ),
                        .init(
                            kind: .changed, symbol: "flag.checkered", title: "End of a chapter",
                            text: "A redesigned end-of-chapter page."
                        ),
                        .init(
                            kind: .fixed, symbol: "forward.end", title: "Next chapter",
                            text: "The next chapter button appears when there is one."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 1),
                    date: day(2025, 5, 26),
                    notes: [
                        .init(
                            kind: .added, symbol: "sparkles", title: "Recommendations",
                            text: "Very rough first pass at recs."
                        ),
                        .init(
                            kind: .added, symbol: "list.bullet", title: "Chapter actions",
                            text: "Long-press a chapter for quick actions."
                        ),
                        .init(
                            kind: .added, symbol: "photo", title: "Page menu",
                            text: "Long-press a page in the reader to save or share it."
                        ),
                        .init(
                            kind: .changed, symbol: "rotate.right", title: "Every orientation",
                            text: "Every reading mode works in portrait and landscape."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 0),
                    date: day(2025, 5, 12),
                    notes: [
                        .init(
                            kind: .added, symbol: "books.vertical", title: "First release",
                            text: "Library with search, filters and sorting."
                        ),
                        .init(
                            kind: .added, symbol: "book", title: "Reader",
                            text: "Vertical and horizontal reading, with your progress tracked."
                        ),
                        .init(
                            kind: .added, symbol: "play.fill", title: "Continue",
                            text: "A series' page offers to continue where you left off."
                        ),
                    ]
                ),
            ]
        ),
        Revision(
            number: 3, stack: "Swift", started: day(2024, 9, 8),
            releases: [
                Release(
                    version: DatabaseVersion(1, 2, 1),
                    date: day(2024, 9, 25),
                    notes: [
                        .init(
                            kind: .changed, symbol: "rectangle.on.rectangle",
                            title: "Home carousel",
                            text: "The home carousel loops."
                        ),
                        .init(
                            kind: .fixed, symbol: "doc.on.doc", title: "Doubled first page",
                            text: "A chapter no longer shows its first page twice."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 2, 0),
                    date: day(2024, 9, 23),
                    notes: [
                        .init(
                            kind: .added, symbol: "scroll", title: "Webtoon reading",
                            text: "A continuous vertical mode for long-strip series."
                        ),
                        .init(
                            kind: .added, symbol: "line.3.horizontal.decrease",
                            title: "Library filters",
                            text: "Search, filter and sort the library."
                        ),
                        .init(
                            kind: .fixed, symbol: "person.badge.key", title: "Several trackers",
                            text: "Linking a series to more than one tracker no longer fails."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 1, 0),
                    date: day(2024, 9, 21),
                    notes: [
                        .init(
                            kind: .added, symbol: "plus.magnifyingglass", title: "Zoom and save",
                            text: "Zoom and pan a page, and save it to Photos or copy it."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.down.to.line", title: "Continuous reading",
                            text: "The next chapter follows on without leaving the reader."
                        ),
                        .init(
                            kind: .added, symbol: "arrow.triangle.2.circlepath",
                            title: "Source sync",
                            text: "Sources stay in sync, each with its own icon."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 0),
                    date: day(2024, 9, 19),
                    notes: [
                        .init(
                            kind: .added, symbol: "books.vertical", title: "First release",
                            text: "Swift rewrite with Home, Library and a reader."
                        )
                    ]
                ),
            ]
        ),
        Revision(
            number: 2, stack: "Swift", started: day(2024, 7, 16),
            releases: [
                Release(
                    version: DatabaseVersion(1, 1, 0),
                    date: day(2024, 8, 25),
                    notes: [
                        .init(
                            kind: .added, symbol: "globe", title: "Sources",
                            text: "Browse series from sources."
                        ),
                        .init(
                            kind: .added, symbol: "waveform", title: "Haptics",
                            text: "Haptics on taps. New font too."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 0),
                    date: day(2024, 8, 18),
                    notes: [
                        .init(
                            kind: .added, symbol: "swift", title: "Native iOS",
                            text: "Rewrote it in Swift. Library is stored locally now."
                        )
                    ]
                ),
            ]
        ),
        Revision(
            number: 1, stack: "React Native", started: day(2024, 6, 9),
            releases: [
                Release(
                    version: DatabaseVersion(1, 3, 0),
                    date: day(2024, 7, 16),
                    notes: [
                        .init(
                            kind: .added, symbol: "arrow.right.to.line", title: "Page jumping",
                            text: "Jump straight to any page of a chapter."
                        ),
                        .init(
                            kind: .added, symbol: "slider.horizontal.3", title: "Reader settings",
                            text: "Settings for how the reader shows pages."
                        ),
                        .init(
                            kind: .changed, symbol: "hare", title: "Faster pages",
                            text: "Pages size themselves to the screen and scroll faster."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 2, 0),
                    date: day(2024, 7, 11),
                    notes: [
                        .init(
                            kind: .added, symbol: "server.rack", title: "Own server",
                            text: "Sources go through my own server now."
                        ),
                        .init(
                            kind: .added, symbol: "plus.magnifyingglass", title: "Zoom",
                            text: "Zoom into a page."
                        ),
                        .init(
                            kind: .added, symbol: "hand.tap", title: "Reader menu",
                            text: "Tap a page to bring up the reader's controls."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 1, 0),
                    date: day(2024, 7, 6),
                    notes: [
                        .init(
                            kind: .added, symbol: "sun.max", title: "Light mode",
                            text: "Light mode."
                        ),
                        .init(
                            kind: .added, symbol: "list.bullet", title: "Chapter list",
                            text: "A full chapter list for each series."
                        ),
                        .init(
                            kind: .fixed, symbol: "arrow.uturn.backward", title: "Navigation",
                            text: "Going back returns to the right screen."
                        ),
                    ]
                ),
                Release(
                    version: DatabaseVersion(1, 0, 0),
                    date: day(2024, 6, 14),
                    notes: [
                        .init(
                            kind: .added, symbol: "leaf", title: "Where it started",
                            text: "First version. MangaDex only, list saved on device."
                        )
                    ]
                ),
            ]
        ),
    ]
}
