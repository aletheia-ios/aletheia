//
//  SearchLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var searchField: XCUIElement {
        searchFields.firstMatch
    }

    var recentHeader: XCUIElement {
        text("Recent")
    }

    var seriesQuery: String {
        "solo leveling"
    }

    var emptyQuery: String {
        "xqzvw"
    }

    var recordedQuery: String {
        "witch"
    }

    var unrecordedQuery: String {
        "qkzjx"
    }

    var recentEntry: XCUIElement {
        buttons[seriesQuery].firstMatch
    }

    var refineButton: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Refine'")).firstMatch
    }

    var sortButton: XCUIElement {
        buttons.containing(.image, identifier: "arrow.up.arrow.down").firstMatch
    }

    var card: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'card.'")).firstMatch
    }

    func search(_ query: String) {
        searchField.tap()
        searchField.typeText("\(query)\n")
    }

    var picksCard: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picked for You'")).firstMatch
    }

    var storyCard: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Search by Story'")).firstMatch
    }

    var storyField: XCUIElement {
        element("Describe a story")
    }

    var backToTop: XCUIElement {
        buttons["Back to Top"].firstMatch
    }

    var feedRow: XCUIElement {
        descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS '01' AND NOT (label CONTAINS 'Placeholder')"))
            .firstMatch
    }

    var rhythmTitle: XCUIElement {
        staticTexts.matching(
            NSPredicate(
                format: "label IN %@", ["Early bird", "Afternoon reader", "Evening reader", "Night owl"])
        ).firstMatch
    }

    var statusTitle: XCUIElement {
        staticTexts.matching(
            NSPredicate(format: "label IN %@", ["You chase the new stuff", "You finish what you start"])
        ).firstMatch
    }
}

extension ScreenMapCase {
    var v4: [String] {
        ["-recommender.packId", "v4", "-search.picks.wrappedShownDay", "0"]
    }

    func openPicks(hold: [String] = []) {
        launch(.populated, hold: hold, arguments: v4)

tap(app.tab("Search"))
        tap(app.picksCard)
    }

    func openStory(hold: [String] = [], fault: [String] = [], recents: String = "()") {
        launch(.populated, hold: hold, fault: fault, arguments: v4 + ["-search.story.recent", recents])

tap(app.tab("Search"))
        tap(app.storyCard)
    }

    func closeWrapped() {
        tap(app.storySkip)
        tap(app.buttons["See Your Picks"])
        expectAbsent(app.buttons["See Your Picks"])
    }

    func advanceStory() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
    }

    func scrollToBackToTop() {
        for _ in 0..<12 where !app.backToTop.exists {
            app.swipeUp()
        }
    }

    func describeStory(_ text: String) {
        tap(app.storyField)
        app.storyField.typeText("\(text)\n")
    }
}
