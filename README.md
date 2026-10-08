# Aletheia

An offline-first reader for series, manhwa, and manhua. iPhone, iOS 26+.

<!-- todo: replace the temporary destination with the testflight invitation url -->

[Join TestFlight](https://www.google.com)

Aletheia keeps your library and reading progress on your iPhone. It merges releases from
different sources into one title and can download chapters for offline reading.

## Features

### Reader

Choose continuous scrolling or paged reading, with vertical, left-to-right, and right-to-left
layouts. Set a reading mode per series, configure tap zones, pinch to zoom, or let auto-scroll
and timed page advances set the pace. Adjust side padding, dimming, warmth, grayscale, and the
darkness of the reader controls.

Save to Panels keeps a snapshot of a page, with a note if you want one. Saved panels can be
browsed by title or date, opened back in the reader if the chapter is still there, or shared.

### Downloads

Downloads run from a queue that shows progress, errors and lets you cancel. Downloaded
chapters, library details and reading progress all work offline. Storage usage is in Settings.
Searching, fetching new chapters and tracker sync need a connection.

### Sources

Add source lists, install source extensions, and keep them updated from the Sources tab.
Search across enabled sources or browse one source with its own filters and sorting options.

One library title can hold releases from several sources. Source, language and scanlator
preferences decide which chapter versions show first. Titles, covers and descriptions can be
picked from any linked source, and switching sources keeps the same library entry.

### Library

Collections, reading status, and filters for progress, publication status, tags, authors,
sources and trackers. Each collection has its own sort.

Smart collections fill from rules over metadata, progress, activity, language,
source, tracking and download state. A title can be in more than one collection.

### Recommendations and translation

Explore **Similar Titles** from a series' details screen. Recommendations run on your device
using a model you download in Settings.

Select text on a page to translate it without leaving the reader. Choose Apple's on-device
translation, or Google and DeepL, which receive the recognised text through their services.
An optional downloadable Panel Detector runs on device and finds the speech bubbles for you.

### Tracking

Syncs progress and status with AniList, MyAnimeList and MangaBaka. Local and remote progress
differences are shown before syncing. A library can also be rebuilt from a tracker list.

Reading Activity has session history, charts and a heatmap. Release dates are guessed from
recent chapter history.

### Privacy

Collections can be hidden from Home, sources excluded from global search, and either locked
behind Face ID. The lock is per collection or source, so a title in another collection is still visible.

Incognito Activity pauses reading history. Full also pauses progress, read dates and
tracker updates. Saving panels or marking chapters read still saves.

### Backups

Manual export, or scheduled backups to a chosen folder. A backup has titles, chapter progress,
source references, tracker links, collections and reading history.

Restoring replaces the current library. Not included: downloaded images, covers, panels
and app preferences.

## Build from Source

Needs Xcode with an iOS 26 SDK. Dependencies are Swift packages.

1. Clone this repository and open `aletheia.xcodeproj`.
2. Let Xcode resolve the package dependencies, then select the `aletheia` scheme.
3. Configure signing and team-owned bundle identifiers for the app and its `RecommendationModels`
   extension. Both targets must share an App Group available to your team; keep its identifier
   consistent in the entitlements, app Info.plist, and `Constants/App.swift`.
4. Select your iPhone as the destination and build from Xcode.
5. Before committing, install the git hooks once with `brew install lefthook && lefthook install`.
   They check new comments against [Comments](aletheia/Aletheia.docc/Architecture/Comments.md) and
   the commit message format.

The interface uses SwiftUI and UIKit, with GRDB and SQLite for local persistence.

