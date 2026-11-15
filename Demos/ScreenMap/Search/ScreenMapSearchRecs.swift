//
//  ScreenMapSearchRecs.swift
//  Demos
//
//  Created by Angelo Carasig on 10/11/2026.
//

import XCTest

final class ScreenMapSearchRecs: ScreenMapCase {
    private let story = "a villainess trying to avoid her doomed ending"

    func testPicksPopulated() {
        openPicks()
        closeWrapped()
        capture("search.picks.populated", settledOn: app.feedRow)
    }

    func testPicksLoading() {
        openPicks(hold: ["picks"])
        closeWrapped()
        capture(
            "search.picks.loading",
            settledOn: app.text("Weighted toward your last 7 days of reading, refreshed each day."))
    }

    func testPicksEmpty() {
        openPicks(hold: ["picks-empty"])
        closeWrapped()
        capture("search.picks.empty", settledOn: app.text("Nothing Picked Yet"))
    }

    func testPicksBackToTop() {
        openPicks()
        closeWrapped()
        expect(app.feedRow)
        scrollToBackToTop()
        app.swipeUp()
        capture("search.picks.back-to-top", settledOn: app.backToTop)
    }

    func testStoryIdle() {
        openStory(recents: "(\"\(story)\")")
        capture("search.story.idle", settledOn: app.buttons[story].firstMatch)
    }

    func testStoryRecentsEmpty() {
        openStory()
        capture("search.story.recents-empty", settledOn: app.text("No Recent Searches"))
    }

    func testStoryPreparing() {
        openStory(hold: ["story-prepare"])
        describeStory(story)
        capture("search.story.preparing", settledOn: app.text("Getting Search Ready"))
    }

    func testStorySearching() {
        openStory(hold: ["story-search"])
        describeStory(story)
        expectAbsent(app.text("Describe what happens"))
        capture("search.story.searching", settledOn: app.navigationBars.firstMatch)
    }

    func testStoryResults() {
        openStory()
        describeStory(story)
        capture("search.story.results", settledOn: app.feedRow)
    }

    func testStoryEmpty() {
        openStory(hold: ["story-empty"])
        describeStory(story)
        capture("search.story.empty", settledOn: app.text("No Matching Titles"))
    }

    func testStoryFailed() {
        openStory(fault: ["story-search"])
        describeStory(story)
        capture("search.story.failed", settledOn: app.text("Couldn't Search"))
    }

    func testStoryBackToTop() {
        openStory()
        describeStory(story)
        expect(app.feedRow)
        scrollToBackToTop()
        capture("search.story.back-to-top", settledOn: app.backToTop)
    }

    func testWrappedWeek() {
        openPicks()
        capture("search.wrapped.week.playing", settledOn: app.text("Your week in reading"))
    }

    func testWrappedPaused() {
        openPicks(hold: ["wrapped-paused"])
        capture("search.wrapped.story.paused", settledOn: app.text("Your week in reading"))
    }

    func testWrappedThemes() {
        openPicks()
        expect(app.text("Your week in reading"))
        advanceStory()
        capture("search.wrapped.themes.playing", settledOn: app.text("This week you've been into"))
    }

    func testWrappedStatus() {
        openPicks()
        expect(app.text("Your week in reading"))
        advanceStory()
        expect(app.text("This week you've been into"))
        advanceStory()
        capture("search.wrapped.status.playing", settledOn: app.statusTitle)
    }

    func testWrappedRhythm() {
        openPicks()
        expect(app.text("Your week in reading"))
        advanceStory()
        expect(app.text("This week you've been into"))
        advanceStory()
        expect(app.statusTitle)
        advanceStory()
        capture("search.wrapped.rhythm.playing", settledOn: app.rhythmTitle)
    }

    func testWrappedRecap() {
        openPicks()
        tap(app.storySkip)
        capture("search.wrapped.recap.shown", settledOn: app.text("The last 7 days, in short."))
    }
}
