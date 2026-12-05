//
//  Changelog.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

enum Changelog {
    enum Kind: String, CaseIterable, Sendable {
        case added = "Added"
        case changed = "Changed"
        case fixed = "Fixed"
    }

    struct Note: Identifiable, Sendable {
        let kind: Kind
        let symbol: String
        let title: String
        let text: String

        var id: String { "\(kind.rawValue) \(title)" }
    }

    struct Release: Identifiable, Sendable {
        let version: DatabaseVersion
        let date: Date
        let notes: [Note]

        var id: String { version.description }
    }

    static let releases: [Release] = [
        Release(
            version: DatabaseVersion(1, 8, 1),
            date: day(2026, 12, 3),
            notes: [
                .init(
                    kind: .changed, symbol: "memorychip", title: "Lighter on memory",
                    text:
                        "Home covers are sized to the space they fill, and images held in memory are capped, so the app uses less memory as you browse."
                ),
                .init(
                    kind: .changed, symbol: "sparkles", title: "Picked for You",
                    text:
                        "Picked for You builds its rails in batches and keeps them. It stops working when you leave and picks up where it left off when you come back."
                ),
                .init(
                    kind: .changed, symbol: "square.grid.3x3", title: "Source cover wall",
                    text:
                        "The cover wall on a source's page moves more smoothly and pauses while it's off screen."
                ),
                .init(
                    kind: .changed, symbol: "text.book.closed",
                    title: "Chapter titles in the reader",
                    text: "The reader no longer shows a title that only repeats the chapter number."
                ),
                .init(
                    kind: .changed, symbol: "line.3.horizontal.decrease.circle",
                    title: "Source search",
                    text:
                        "A source's search runs once you stop changing filters, and not again if they end up where they were."
                ),
                .init(
                    kind: .changed, symbol: "gauge.with.dots.needle.67percent",
                    title: "Smoother in the background",
                    text:
                        "Backups, reading text in saved panels and background refreshes no longer hold up the app or check in every second."
                ),
                .init(
                    kind: .fixed, symbol: "bookmark", title: "Panel notes",
                    text: "A note added to a saved panel in the reader is kept instead of lost."
                ),
                .init(
                    kind: .fixed, symbol: "arrow.clockwise", title: "Try Again after Reload",
                    text:
                        "After Reload Chapter fails, Try Again fetches the chapter fresh instead of the copy saved on your device."
                ),
                .init(
                    kind: .fixed, symbol: "photo", title: "Home covers",
                    text:
                        "Covers on Home fill their space sharply, and Recently Added covers you've seen before show at once."
                ),
                .init(
                    kind: .fixed, symbol: "cpu", title: "Recommendations",
                    text:
                        "The part of the app that runs recommendations is included in the install again."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 8, 0),
            date: day(2026, 11, 10),
            notes: [
                .init(
                    kind: .added, symbol: "sparkles", title: "What's new",
                    text: "After an update, Home shows a banner that opens the changelog."
                ),
                .init(
                    kind: .added, symbol: "xmark.circle", title: "Model downloads",
                    text: "Cancel a recommendation model while it downloads."
                ),
                .init(
                    kind: .changed, symbol: "cpu", title: "Recommendations settings",
                    text:
                        "Recommendations settings show which model is in use, what it powers and which one is recommended."
                ),
                .init(
                    kind: .changed, symbol: "character.bubble", title: "Translations settings",
                    text: "Translations settings follow the same layout as the rest of Settings."
                ),
                .init(
                    kind: .changed, symbol: "text.alignleft", title: "Wording",
                    text: "Messages across the app say plainly what happened and what to do next."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 7),
            date: day(2026, 11, 10),
            notes: [
                .init(
                    kind: .changed, symbol: "magnifyingglass", title: "Series search",
                    text:
                        "Series search opens as its own screen, so you can swipe back to where you were."
                ),
                .init(
                    kind: .fixed, symbol: "checkmark.shield", title: "Cloudflare checks",
                    text:
                        "Verification sheets could flash up and vanish with nothing to tap. Checks that clear by themselves stay out of your way."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 6),
            date: day(2026, 11, 7),
            notes: [
                .init(
                    kind: .fixed, symbol: "internaldrive", title: "App size",
                    text:
                        "The App Store listed Aletheia at over 500 MB. It shows the app's real size."
                )
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 5),
            date: day(2026, 11, 6),
            notes: [
                .init(
                    kind: .added, symbol: "hand.draw", title: "Swipe a chapter",
                    text:
                        "On iOS 27, swipe a chapter right to mark it read or unread, or left to download it or delete its download."
                ),
                .init(
                    kind: .changed, symbol: "eye.slash",
                    title: "Adult covers in a source's results",
                    text:
                        "Covers of adult series are blurred in a source's search results until you tap Reveal. A new search blurs them again."
                ),
                .init(
                    kind: .fixed, symbol: "network", title: "MangaDex",
                    text: "Searches, covers and chapters from MangaDex load again."
                ),
                .init(
                    kind: .fixed, symbol: "photo", title: "Covers everywhere",
                    text:
                        "Covers in your library, on Home and in Insights load with the same settings as the source they come from."
                ),
                .init(
                    kind: .fixed, symbol: "pause.circle", title: "Series on hiatus",
                    text:
                        "With AniList linked, a series on hiatus shows as Hiatus instead of Ongoing."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 4),
            date: day(2026, 10, 30),
            notes: [
                .init(
                    kind: .added, symbol: "link", title: "Reconnect disconnected series",
                    text:
                        "Disconnected Sources has one Reconnect action. A series is never searched on a source it already has, and one already on every source you pick is marked and can be skipped."
                ),
                .init(
                    kind: .changed, symbol: "info.circle", title: "Clearer source details",
                    text:
                        "A source's About & Settings sheet describes what it can do in plain words, and the captions under each setting say what the setting does."
                ),
                .init(
                    kind: .changed, symbol: "checkmark.circle", title: "Finishing a migration",
                    text:
                        "When nothing is left in a migration queue, an End Session button appears."
                ),
                .init(
                    kind: .fixed, symbol: "shield.lefthalf.filled",
                    title: "Verification in the Sources list",
                    text:
                        "A source waiting on its site check shows Verification needed in amber instead of Access denied in red."
                ),
                .init(
                    kind: .fixed, symbol: "checkmark.shield", title: "Site checks",
                    text:
                        "The verification checkbox some sources show is found and completed more reliably."
                ),
                .init(
                    kind: .fixed, symbol: "photo", title: "Covers and pages",
                    text: "Images from sources that check where a request came from load again."
                ),
                .init(
                    kind: .fixed, symbol: "chart.bar", title: "Update activity labels",
                    text: "Day labels in the update chart sit centred under their bars."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 3),
            date: day(2026, 10, 29),
            notes: [
                .init(
                    kind: .added, symbol: "checkmark.circle", title: "Save exact matches in bulk",
                    text:
                        "In the migration queue, save every series on the page with a single title match in one go."
                ),
                .init(
                    kind: .added, symbol: "magnifyingglass", title: "Adult-only sources in search",
                    text:
                        "Choose whether global search includes adult-only sources. A source you hide stays hidden."
                ),
                .init(
                    kind: .added, symbol: "waveform", title: "Haptics",
                    text:
                        "Tabs, links, section folds and settings tap back, and opening a series gives a firmer tap."
                ),
                .init(
                    kind: .added, symbol: "number", title: "Source identity",
                    text:
                        "A source's details show its fingerprint and the list it came from. Tap it to copy the full fingerprint."
                ),
                .init(
                    kind: .changed, symbol: "list.bullet", title: "Source lists explained",
                    text: "The Source Lists screen says where lists come from and how to add one."
                ),
                .init(
                    kind: .fixed, symbol: "arrow.triangle.2.circlepath",
                    title: "Tracker sheet after a sync",
                    text: "The tracker sheet could show stale details after a sync."
                ),
                .init(
                    kind: .fixed, symbol: "keyboard", title: "Smart collection form",
                    text: "The smart collection form no longer opens with the keyboard covering it."
                ),
                .init(
                    kind: .fixed, symbol: "book", title: "Progress on added sources",
                    text: "Adding a source to a series now keeps the chapters you had already read."
                ),
                .init(
                    kind: .fixed, symbol: "exclamationmark.triangle",
                    title: "Failures with many series",
                    text: "The Failures screen could lag when a lot of series were failing."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 2),
            date: day(2026, 10, 26),
            notes: [
                .init(
                    kind: .added, symbol: "book", title: "Read on from a session",
                    text: "Long-press a reading session in Activity to open the chapter it was in."
                ),
                .init(
                    kind: .changed, symbol: "chevron.up", title: "Earlier chapters",
                    text:
                        "A series' chapter list still opens where you're up to, with a button above it that shows the chapters before. A filter starts it at the next chapter that matches."
                ),
                .init(
                    kind: .changed, symbol: "circle.dashed", title: "Edit at the bottom of Library",
                    text:
                        "Edit and Select All sit in the glass bar at the bottom of Library, and unread counts stay on each series while you pick."
                ),
                .init(
                    kind: .changed, symbol: "plus.magnifyingglass", title: "Taps on a zoomed page",
                    text:
                        "Tapping a zoomed-in page opens the menu rather than moving the page or turning it."
                ),
                .init(
                    kind: .changed, symbol: "lock", title: "Braille titles",
                    text:
                        "Series and collections hidden behind Face ID show their names in Braille."
                ),
                .init(
                    kind: .changed, symbol: "circle.grid.3x3", title: "Recommendation cards",
                    text: "Similar titles on a series' page carry a halftone echo of their cover."
                ),
                .init(
                    kind: .changed, symbol: "arrow.clockwise", title: "Smoother retries",
                    text:
                        "Retrying a failed source keeps its card steady and shows a spinner in place of the button."
                ),
                .init(
                    kind: .fixed, symbol: "photo", title: "Blurry MangaBaka covers",
                    text: "Covers from MangaBaka could look blurry."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 1),
            date: day(2026, 10, 20),
            notes: [
                .init(
                    kind: .added, symbol: "text.viewfinder", title: "Find a page's text",
                    text:
                        "Find Text in a page's menu picks out its speech bubbles. Tap one to read it aloud, copy it or translate it. Needs the Panel Detector in Settings > Translations."
                ),
                .init(
                    kind: .added, symbol: "character.cursor.ibeam", title: "Select text on a page",
                    text:
                        "Select Text in a page's menu lets you select, copy or look up any words on it."
                ),
                .init(
                    kind: .added, symbol: "arrow.down.to.line.circle", title: "Download ahead",
                    text: "Download the next 1, 5, 10 or 25 chapters from a series' menu."
                ),
                .init(
                    kind: .added, symbol: "antenna.radiowaves.left.and.right",
                    title: "Mobile data and cleanup",
                    text:
                        "Choose whether downloads use mobile data, ask first or wait for Wi-Fi, and have chapters deleted once you've read them. Both are in Settings > Storage."
                ),
                .init(
                    kind: .added, symbol: "gauge.with.dots.needle.67percent", title: "Performance",
                    text:
                        "Settings > Performance shows how fast the app launches and opens screens on this device, from reports that stay on it unless you share them."
                ),
                .init(
                    kind: .changed, symbol: "arrow.clockwise", title: "New or found chapters",
                    text:
                        "Refreshing a series counts new chapters apart from ones it has only just found, such as copies on another source."
                ),
                .init(
                    kind: .changed, symbol: "list.bullet",
                    title: "Chapters from where you're up to",
                    text:
                        "A series' chapter list opens at your Continue chapter and the ones after it."
                ),
                .init(
                    kind: .changed, symbol: "rectangle.stack", title: "Redesigned series cards",
                    text:
                        "New Chapters, reading sessions and downloads share a cleaner card, and a session that finished no chapter shows the one you were in and how far you got."
                ),
                .init(
                    kind: .changed, symbol: "checklist", title: "Clearer selection bar",
                    text:
                        "Selecting series in Library gives menus for collections, refreshing and read state, and a bin to remove them."
                ),
                .init(
                    kind: .fixed, symbol: "wand.and.sparkles", title: "Wand searching twice",
                    text: "Pressing the wand again could search pages it had already searched."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 7, 0),
            date: day(2026, 10, 19),
            notes: [
                .init(
                    kind: .added, symbol: "sparkles", title: "Picked for You",
                    text:
                        "A new card in Search opens a look back at your last 7 days of reading, then series picked from what you read. Needs the v4 model in Settings > Recommendations."
                ),
                .init(
                    kind: .added, symbol: "text.magnifyingglass", title: "Search by Story",
                    text: "Describe what happens in a series and get titles that match the story."
                ),
                .init(
                    kind: .added, symbol: "square.stack.3d.up", title: "Similar titles by theme",
                    text:
                        "With the v4 model, a series' page shows rails of similar titles grouped by what they share, and marks the ones already in your library."
                ),
                .init(
                    kind: .changed, symbol: "magnifyingglass", title: "Redesigned Search",
                    text:
                        "The search field sits above the keyboard and moves to the top once you search. Results are grouped by source, and a source that found nothing or failed can be retried on its own."
                ),
                .init(
                    kind: .changed, symbol: "rectangle.stack", title: "Search every source",
                    text:
                        "Searching every source for a title opens in a sheet, with exact title matches first and everything else by source below."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 6, 4),
            date: day(2026, 10, 18),
            notes: [
                .init(
                    kind: .changed, symbol: "bolt", title: "Faster launch and library",
                    text:
                        "The app starts sooner, Library and Home open faster, and unread counts stay quick however large your library grows."
                ),
                .init(
                    kind: .changed, symbol: "hare", title: "Quicker screens",
                    text:
                        "Activity, Search, Settings and Saved Panels open faster, and the backup screens no longer pause while a backup is read."
                ),
                .init(
                    kind: .fixed, symbol: "puzzlepiece.extension", title: "Sources while loading",
                    text:
                        "Sources could briefly say you had no source lists before it finished loading."
                ),
                .init(
                    kind: .fixed, symbol: "photo", title: "Covers that won't load",
                    text:
                        "A cover that couldn't load kept shimmering in Failures, while moving series and when adding a series you already have. It shows a placeholder instead."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 6, 3),
            date: day(2026, 10, 16),
            notes: [
                .init(
                    kind: .changed, symbol: "bolt", title: "Faster start",
                    text:
                        "Home appears sooner after launch and answers your first tap earlier. Library opens faster the first time too."
                ),
                .init(
                    kind: .changed, symbol: "arrow.triangle.2.circlepath",
                    title: "Restore from a tracker",
                    text:
                        "Pick a tracker by its account and reading stats, then go straight to your series while they load. Skip one, or bring a skipped one back, as you go."
                ),
                .init(
                    kind: .added, symbol: "chart.pie", title: "Moving progress",
                    text:
                        "While moving or restoring series, the chart button shows how many are saved, already linked, skipped and still to go."
                ),
                .init(
                    kind: .changed, symbol: "puzzlepiece.extension",
                    title: "Choosing a source to move from",
                    text:
                        "Each source shows its version, an 18+ tag where it applies, how many of your series use it and how many chapters you've read there."
                ),
                .init(
                    kind: .changed, symbol: "person.crop.circle.badge.checkmark",
                    title: "Your tracker entry",
                    text:
                        "Save sits at the bottom of a tracker entry, and the entry shows how long ago it last synced, kept up to date."
                ),
                .init(
                    kind: .fixed, symbol: "gauge.with.dots.needle.67percent",
                    title: "Slow tracker details",
                    text: "Opening a series' tracker entry could take a moment to appear."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 6, 2),
            date: day(2026, 10, 15),
            notes: [
                .init(
                    kind: .added, symbol: "checkmark.circle", title: "Select several series",
                    text:
                        "Tap Edit in Library to pick series, then add them to a collection, mark them read or unread, refresh them or remove them in one go."
                ),
                .init(
                    kind: .added, symbol: "hand.tap", title: "Series shortcuts",
                    text: "Long-press a series in Library for the same actions on just that one."
                ),
                .init(
                    kind: .changed, symbol: "character.book.closed",
                    title: "English tracker titles",
                    text:
                        "AniList, MangaBaka and MyAnimeList show a series' English title when they have one, not just its romanized name. Refresh Details updates series you've already linked."
                ),
                .init(
                    kind: .changed, symbol: "exclamationmark.triangle",
                    title: "When a series won't open",
                    text:
                        "You see which source failed and why, with Try Again and Open Series in Browser."
                ),
                .init(
                    kind: .changed, symbol: "hourglass", title: "Refresh on covers",
                    text:
                        "A series being checked shows a turning hourglass, and a selected one keeps its checkmark in the corner while it refreshes."
                ),
                .init(
                    kind: .changed, symbol: "sparkles", title: "Insights card",
                    text:
                        "The Insights card on a series shows a different fact about your reading each visit. It unlocks once you've read enough of the series."
                ),
                .init(
                    kind: .changed, symbol: "hand.tap", title: "Small touches",
                    text:
                        "Tap anywhere on a series' tags to show them all, or a name beside the storage chart to pick it. More taps now come with a light haptic."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 6, 1),
            date: day(2026, 10, 15),
            notes: [
                .init(
                    kind: .changed, symbol: "line.3.horizontal.decrease.circle",
                    title: "Library filters",
                    text:
                        "Filters sit under Reading, Content, Sources and People tabs, with a search to find any of them. Tap once to include, twice to exclude."
                ),
                .init(
                    kind: .added, symbol: "rectangle.stack.badge.plus",
                    title: "Filters to Smart Collection",
                    text:
                        "Save the filters you've set in Library as a Smart Collection that keeps itself up to date."
                ),
                .init(
                    kind: .added, symbol: "list.bullet.rectangle", title: "Section shortcuts",
                    text:
                        "Long-press a section header in Library to open a random series, collapse the others, mark it all as read or edit the collection."
                ),
                .init(
                    kind: .added, symbol: "arrow.clockwise", title: "Follow a library check",
                    text:
                        "While your library is checked for new chapters, New Chapters shows each series as it's checked and what turned up. You can stop it there too."
                ),
                .init(
                    kind: .changed, symbol: "sunglasses", title: "Simpler incognito",
                    text:
                        "Incognito is one switch, with an option to keep progress and trackers. A bar above the tabs shows it's on, and the reader's sunglasses button turns it off."
                ),
                .init(
                    kind: .changed, symbol: "link", title: "Easier tracker linking",
                    text:
                        "When a tracker's search finds a single entry, it's offered as the match even if its title is written differently."
                ),
                .init(
                    kind: .fixed, symbol: "progress.indicator", title: "Spinners",
                    text:
                        "Loading spinners turn instead of flickering in place, and a tracker's arrow on a series page no longer keeps spinning after it syncs."
                ),
                .init(
                    kind: .fixed, symbol: "chart.bar", title: "Reading chart labels",
                    text: "The label on a selected bar could be see-through or float well above it."
                ),
                .init(
                    kind: .fixed, symbol: "number", title: "Chapters Read total",
                    text: "Editing a tracker's Chapters Read could split the total onto two lines."
                ),
                .init(
                    kind: .fixed, symbol: "square.on.square", title: "Duplicate marker",
                    text:
                        "The dot that flags a possible duplicate on a series page could hide behind its buttons."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 6, 0),
            date: day(2026, 10, 12),
            notes: [
                .init(
                    kind: .added, symbol: "eye.slash", title: "Privacy in Activity",
                    text:
                        "Choose per collection or source whether its series show, blur or hide in Activity. Hidden series leave every total, streak and session list."
                ),
                .init(
                    kind: .added, symbol: "sparkles", title: "Blur in Insights",
                    text:
                        "Blur a collection's or source's series where they appear in another series' Insights story. Their ranks stay as they are."
                ),
                .init(
                    kind: .changed, symbol: "hand.raised", title: "Adult-only sources stay private",
                    text:
                        "Reading from adult-only sources is hidden from Activity and blurred in Insights unless you show it in that source's settings."
                ),
                .init(
                    kind: .changed, symbol: "photo.on.rectangle", title: "Smoother scrolling",
                    text: "Covers and the New Chapters list scroll more smoothly."
                ),
                .init(
                    kind: .fixed, symbol: "arrow.triangle.merge", title: "Merging series",
                    text:
                        "Merging two series left the saved panels and reading history of the one that went away behind."
                ),
                .init(
                    kind: .fixed, symbol: "line.3.horizontal.decrease.circle",
                    title: "Last Checked filter",
                    text:
                        "The Last Checked smart filter matched when a series was first saved, not when its chapters were last checked."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 5, 4),
            date: day(2026, 10, 11),
            notes: [
                .init(
                    kind: .added, symbol: "sparkles", title: "Insights",
                    text:
                        "Play back your story with a series, page by page: when you started, your busiest day, the hours you read most, and how it ranks in your library."
                ),
                .init(
                    kind: .added, symbol: "clock.arrow.circlepath", title: "Read History",
                    text:
                        "See every session you've spent on a series, your reading rhythm over five weeks, and how long until you're caught up."
                ),
                .init(
                    kind: .changed, symbol: "rectangle.split.3x1",
                    title: "More on the Details page",
                    text:
                        "Swipe the cards in a series' Details section to reach Saved Panels, Read History and Insights."
                ),
                .init(
                    kind: .changed, symbol: "square.grid.2x2", title: "Saved panels as a wall",
                    text:
                        "Saved Panels shows each panel uncropped in two columns, tagged with its chapter, and can show one series at a time."
                ),
                .init(
                    kind: .fixed, symbol: "square.on.square", title: "Two listings on one source",
                    text:
                        "A series listed twice on the same source shows a short code beside each, so priorities, refresh results, the reader and Failures tell them apart."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 5, 3),
            date: day(2026, 10, 9),
            notes: [
                .init(
                    kind: .fixed, symbol: "sparkles", title: "Similar Titles after reading",
                    text:
                        "Similar Titles could fail, or close the app, on the first series you opened after reading. It now loads."
                ),
                .init(
                    kind: .fixed, symbol: "internaldrive", title: "Storage freed",
                    text:
                        "Old copies of the recommendation model that piled up with each update are cleared on launch."
                ),
                .init(
                    kind: .added, symbol: "hand.point.up.left", title: "New chapter shortcuts",
                    text:
                        "Long-press a series under New Chapters to start the next chapter, or mark its new chapters as read."
                ),
                .init(
                    kind: .added, symbol: "arrow.clockwise", title: "Check from New Chapters",
                    text:
                        "Pull down or use the refresh button on New Chapters to check your library for new chapters."
                ),
                .init(
                    kind: .changed, symbol: "exclamationmark.triangle",
                    title: "Why a source is down",
                    text:
                        "A source that isn't responding now says why, such as timed out or access denied."
                ),
                .init(
                    kind: .changed, symbol: "checkmark.shield",
                    title: "Verification asks before closing",
                    text:
                        "Closing a source's verification now asks first, since the source won't load until you verify."
                ),
                .init(
                    kind: .changed, symbol: "text.bubble", title: "Wording",
                    text: "Reworded a bunch of titles, alerts and empty screens."
                ),
                .init(
                    kind: .fixed, symbol: "wand.and.sparkles", title: "Wand errors",
                    text: "The wand now tells you why when it can't run."
                ),
                .init(
                    kind: .fixed, symbol: "chart.bar", title: "Reading activity",
                    text:
                        "Pages read now count from the page you start on, and time spent reading shows even when no chapter was finished."
                ),
                .init(
                    kind: .fixed, symbol: "rectangle.portrait", title: "Pages going black",
                    text:
                        "A page could turn black after scrolling back to it, or fail every time it opened. Both now load."
                ),
                .init(
                    kind: .changed, symbol: "arrow.clockwise", title: "Reload fetches fresh pages",
                    text:
                        "Reloading a chapter from the reader's menu now downloads its pages again instead of reusing saved copies."
                ),
                .init(
                    kind: .changed, symbol: "hand.tap", title: "Named reader buttons",
                    text:
                        "Every button in the reader now has a name for VoiceOver, and Tap Zones has a hand icon."
                ),
                .init(
                    kind: .changed, symbol: "accessibility", title: "Easier to see, reach and hear",
                    text:
                        "Home holds still with Reduce Motion or VoiceOver on, reader buttons are easier to tap, pages and chapters are read aloud, and series cards grow with larger text."
                ),
                .init(
                    kind: .fixed, symbol: "person.crop.circle.badge.exclamationmark",
                    title: "Tracker badges",
                    text:
                        "Tracker icons on Home now grey out when you need to sign in, instead of looking synced."
                ),
                .init(
                    kind: .fixed, symbol: "arrow.left.and.right", title: "Right to left controls",
                    text:
                        "In right to left reading, the page slider and chapter arrows now run the same way as the pages."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 5, 2),
            date: day(2026, 10, 8),
            notes: [
                .init(
                    kind: .added, symbol: "arrow.clockwise", title: "Reload Page",
                    text: "Long-press a page to load it again, even one that never appeared."
                ),
                .init(
                    kind: .added, symbol: "ladybug", title: "Crash reports in Logs",
                    text:
                        "If the app closes unexpectedly, the next launch adds what happened to Settings > Logs, under crash."
                ),
                .init(
                    kind: .changed, symbol: "wand.and.sparkles", title: "Panel Detector",
                    text:
                        "The bubble detector is now the Panel Detector. Get it again in Settings > Translations to keep using the wand."
                ),
                .init(
                    kind: .changed, symbol: "memorychip", title: "Lighter Similar Titles",
                    text:
                        "The model now loads when you open a series and steps aside while you read, leaving more memory for pages."
                ),
                .init(
                    kind: .changed, symbol: "doc.text.magnifyingglass", title: "Clearer logs",
                    text:
                        "Logs now say which step failed when a model or a page doesn't load, and note any page that never drew."
                ),
                .init(
                    kind: .fixed, symbol: "book.pages", title: "Crashes while reading",
                    text:
                        "Fixed a crash that could close the app while scrolling through a chapter."
                ),
                .init(
                    kind: .fixed, symbol: "rectangle.portrait", title: "Black pages",
                    text:
                        "Long strips that came up as plain black pages in infinite scrolling now load properly."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 5, 1),
            date: day(2026, 10, 6),
            notes: [
                .init(
                    kind: .added, symbol: "sparkle.magnifyingglass", title: "Similar Titles",
                    text:
                        "Two on-device models, v3 and v3.5. Download one in Settings > Recommendations to see titles like the one you're viewing."
                ),
                .init(
                    kind: .changed, symbol: "trash", title: "Older recommendation models",
                    text:
                        "Protostar and Orihime are gone. Any you downloaded are deleted to free up space."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 5, 0),
            date: day(2026, 10, 3),
            notes: [
                .init(
                    kind: .added, symbol: "eye.slash", title: "Incognito Mode",
                    text:
                        "Read without saving history or progress. Bookmarks, saved panels and Mark Completed still save."
                ),
                .init(
                    kind: .added, symbol: "faceid", title: "Lock a source",
                    text:
                        "Face ID lock for sources. Locked ones are hidden from search until unlocked."
                ),
                .init(
                    kind: .added, symbol: "arrow.triangle.branch", title: "Split a series",
                    text: "Move one of a series' sources out into a series of its own."
                ),
                .init(
                    kind: .added, symbol: "arrow.triangle.merge", title: "Possible duplicates",
                    text:
                        "See likely duplicates from a series' menu, and merge even when it is not in your library."
                ),
                .init(
                    kind: .added, symbol: "chart.bar.xaxis", title: "Tracker stats",
                    text: "Tracker account details and stats, on the tracking screen."
                ),
                .init(
                    kind: .added, symbol: "magnifyingglass", title: "Search settings",
                    text: "Choose which sources global search includes."
                ),
                .init(
                    kind: .added, symbol: "internaldrive", title: "Storage",
                    text:
                        "See what Aletheia keeps on your device, clear series you only browsed, and search settings."
                ),
                .init(
                    kind: .added, symbol: "arrow.down.app", title: "Source updates",
                    text:
                        "Home shows when sources have updates. New version is shown before updating or rolling back."
                ),
                .init(
                    kind: .added, symbol: "clock.arrow.circlepath", title: "Backup versions",
                    text:
                        "See which app version made a backup, with a warning when it does not match."
                ),
                .init(
                    kind: .added, symbol: "rectangle.compress.vertical", title: "Fold sections",
                    text: "Fold library sections from their header."
                ),
                .init(
                    kind: .changed, symbol: "house", title: "New home carousel",
                    text: "Redesigned. Shows tracker status per series."
                ),
                .init(
                    kind: .changed, symbol: "rectangle.grid.1x2", title: "New series cards",
                    text: "Redesigned cards in new chapters, downloads and reading history."
                ),
                .init(
                    kind: .changed, symbol: "line.3.horizontal.decrease.circle",
                    title: "Library filter",
                    text: "Quick choices, and filters by source details."
                ),
                .init(
                    kind: .changed, symbol: "bookmark", title: "Saved panels",
                    text: "Easier to save, browse and view full screen."
                ),
                .init(
                    kind: .changed, symbol: "folder", title: "Screen cleanup",
                    text:
                        "Cleaner collection, chapter and source screens. Add a series to a collection from its page."
                ),
                .init(
                    kind: .changed, symbol: "arrow.up.left.and.arrow.down.right",
                    title: "Cover zoom",
                    text: "Series page zooms out of the cover you tapped."
                ),
                .init(
                    kind: .changed, symbol: "book", title: "Faster reader",
                    text:
                        "Loads faster and responds to taps right away. Controls work while a chapter is loading."
                ),
                .init(
                    kind: .changed, symbol: "checkmark.shield", title: "Cloudflare checks",
                    text: "Protected sources get through quicker."
                ),
                .init(
                    kind: .changed, symbol: "exclamationmark.bubble", title: "Source errors",
                    text: "Says what went wrong instead of dumping the raw error."
                ),
                .init(
                    kind: .changed, symbol: "list.bullet.rectangle", title: "Logs",
                    text: "Filter by level and follow new entries live."
                ),
                .init(
                    kind: .fixed, symbol: "book.closed", title: "Reader position",
                    text:
                        "Reader lost its place when chapters updated, or jumped back a chapter."
                ),
                .init(
                    kind: .fixed, symbol: "xmark.octagon", title: "Verification crash",
                    text: "Crash when swiping away a source's verification sheet."
                ),
                .init(
                    kind: .fixed, symbol: "eye.slash", title: "Hidden Cloudflare check",
                    text: "Background Cloudflare check showing on top of the app."
                ),
                .init(
                    kind: .fixed, symbol: "arrow.up.arrow.down", title: "Search jumping",
                    text: "Results jumping around when the next page loads."
                ),
                .init(
                    kind: .fixed, symbol: "photo", title: "Missing covers",
                    text: "Covers not loading for sources behind a login."
                ),
                .init(
                    kind: .fixed, symbol: "textformat", title: "Restored titles",
                    text: "Restore overwrote custom titles with the source's."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 4, 0),
            date: day(2026, 9, 7),
            notes: [
                .init(
                    kind: .changed, symbol: "list.bullet", title: "Source lists",
                    text: "Install sources from source lists instead of waiting for an app update."
                ),
                .init(
                    kind: .added, symbol: "info.circle", title: "Source details",
                    text:
                        "Shows a source's publisher, version and the sites it contacts. Update, roll back or remove from there."
                ),
                .init(
                    kind: .added, symbol: "key", title: "Source settings",
                    text: "Sources can ask for a server URL or API key."
                ),
                .init(
                    kind: .changed, symbol: "arrow.clockwise.icloud", title: "Backups and sources",
                    text:
                        "Backups remember sources and relink series once they're reinstalled."
                ),
                .init(
                    kind: .changed, symbol: "shippingbox", title: "Missing sources",
                    text:
                        "A series keeps its details, progress and collections while its source is missing."
                ),
                .init(
                    kind: .added, symbol: "textformat", title: "Fix capitalisation",
                    text: "Correct a title's capitalisation when a source gets it wrong."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 3, 0),
            date: day(2026, 9, 5),
            notes: [
                .init(
                    kind: .added, symbol: "character.bubble", title: "Translate a page",
                    text:
                        "Translates all the bubbles on a page at once. Works offline after a 38 MB model download."
                ),
                .init(
                    kind: .added, symbol: "slider.horizontal.3", title: "Tune bubble detection",
                    text: "Adjust it when it misses text or mistakes artwork for a bubble."
                ),
                .init(
                    kind: .added, symbol: "externaldrive.badge.timemachine",
                    title: "Automatic backups",
                    text:
                        "Backs up to a folder of your choice. Missed backups run next time the app opens."
                ),
                .init(
                    kind: .added, symbol: "circle.dashed", title: "Restore progress",
                    text: "Restore shows progress now, plus a count of what came back."
                ),
                .init(
                    kind: .added, symbol: "line.3.horizontal.decrease.circle",
                    title: "Filter by author",
                    text:
                        "Filter your library by author, or sort by what you read and in which language."
                ),
                .init(
                    kind: .changed, symbol: "gearshape", title: "Settings layout",
                    text: "Regrouped, and each option has a short explanation."
                ),
                .init(
                    kind: .changed, symbol: "sparkles.rectangle.stack",
                    title: "Smart collection errors",
                    text: "Smart collections say when a rule breaks."
                ),
                .init(
                    kind: .fixed, symbol: "arrow.counterclockwise", title: "Restoring sources",
                    text:
                        "A restore could lose secondary sources and ask for Wi-Fi when it was not needed."
                ),
                .init(
                    kind: .fixed, symbol: "sparkle", title: "Fresh installs",
                    text: "Fresh install sometimes failing on first launch."
                ),
                .init(
                    kind: .fixed, symbol: "cpu", title: "Recommendation models",
                    text: "Models could stay unavailable after their download finished."
                ),
                .init(
                    kind: .fixed, symbol: "magnifyingglass", title: "Library search",
                    text: "Empty library after clearing search."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 2, 1),
            date: day(2026, 9, 2),
            notes: [
                .init(
                    kind: .added, symbol: "sparkles.rectangle.stack", title: "Smart collections",
                    text:
                        "Collections built from rules (chapter language, reading time, sittings) that update on their own."
                ),
                .init(
                    kind: .added, symbol: "pencil", title: "Edit collections",
                    text:
                        "Rename a collection, edit its description, and browse it from one searchable screen."
                ),
                .init(
                    kind: .added, symbol: "arrow.triangle.2.circlepath",
                    title: "Skip chapter checks",
                    text:
                        "Exclude a collection from library chapter checks. Its own refresh still works."
                ),
                .init(
                    kind: .added, symbol: "checklist", title: "Chapter ranges",
                    text: "Mark, download or remove a range of chapters from a chapter's menu."
                ),
                .init(
                    kind: .added, symbol: "text.bubble", title: "Chapter comments",
                    text:
                        "Read per-chapter comments from supported sources, embedded media included."
                ),
                .init(
                    kind: .added, symbol: "lasso", title: "Translate a bubble",
                    text:
                        "Draw around a bubble to translate it. Service is selectable, old translations stay in the chapter."
                ),
                .init(
                    kind: .added, symbol: "book", title: "Reader controls",
                    text:
                        "Set how many pages to preload, reload a broken chapter, see what you're reading."
                ),
                .init(
                    kind: .changed, symbol: "clock.arrow.circlepath", title: "Backups",
                    text:
                        "Backups include reading history and explain what stays on the original device."
                ),
                .init(
                    kind: .fixed, symbol: "book.closed", title: "Finished chapters",
                    text: "Last chapter not saved when leaving the reader."
                ),
                .init(
                    kind: .fixed, symbol: "magnifyingglass", title: "Disabled sources",
                    text: "Disabled sources still showing up in global search."
                ),
                .init(
                    kind: .fixed, symbol: "hand.tap", title: "Page actions",
                    text: "Page actions broken in paged mode."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 2, 0),
            date: day(2026, 8, 30),
            notes: [
                .init(
                    kind: .added, symbol: "square.and.arrow.up", title: "Export and restore",
                    text: "Library export and restore. Can also rebuild from a tracker."
                ),
                .init(
                    kind: .added, symbol: "arrow.left.arrow.right", title: "Migrate sources",
                    text: "Move a series to another source, even when its old one is gone."
                ),
                .init(
                    kind: .added, symbol: "wand.and.stars", title: "Recommendations",
                    text: "Download an on-device recommendation model and choose which one to use."
                ),
                .init(
                    kind: .added, symbol: "arrow.clockwise", title: "Refresh details",
                    text:
                        "Refresh series details by hand or in the background, for the library or one collection."
                ),
                .init(
                    kind: .added, symbol: "lock", title: "Hide and lock",
                    text: "Hide collections and sources, or require Face ID to show them."
                ),
                .init(
                    kind: .added, symbol: "bookmark", title: "Saved panels",
                    text: "Panel bookmarks."
                ),
                .init(
                    kind: .added, symbol: "list.number", title: "Chapter options",
                    text:
                        "Numbering and sorting per series, and filters by source, scanlator or language."
                ),
                .init(
                    kind: .added, symbol: "magnifyingglass", title: "Alternative titles",
                    text: "Search every source for any of a series' alternative titles."
                ),
                .init(
                    kind: .changed, symbol: "house", title: "Home and Activity",
                    text:
                        "Home highlights what you are reading. Activity shows reading stats and Downloads shows storage."
                ),
                .init(
                    kind: .changed, symbol: "folder", title: "Collection controls",
                    text: "Reworked collection sorting and reordering."
                ),
                .init(
                    kind: .fixed, symbol: "checkmark.circle", title: "Read state",
                    text: "Lost read state after adding another source to a series."
                ),
                .init(
                    kind: .fixed, symbol: "magnifyingglass", title: "Library search",
                    text: "Library search could match nothing, even on a fresh install."
                ),
                .init(
                    kind: .fixed, symbol: "house", title: "Reading position on Home",
                    text: "Home showed the last chapter opened, not how far you'd read."
                ),
                .init(
                    kind: .fixed, symbol: "hourglass", title: "Slow updates",
                    text: "Slow status/collection updates."
                ),
            ]
        ),
        Release(
            version: DatabaseVersion(1, 0, 0),
            date: day(2026, 8, 6),
            notes: [
                .init(
                    kind: .added, symbol: "books.vertical", title: "First release",
                    text: "First release."
                )
            ]
        ),
    ]

    static func announces(stored: String?, current: String, hasLibrary: Bool) -> Bool {
        guard hasLibrary, let now = DatabaseVersion(marketing: current) else { return false }

        guard let stored, let before = DatabaseVersion(marketing: stored) else { return true }

        return now > before
    }

    static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
            ?? .distantPast
    }
}
