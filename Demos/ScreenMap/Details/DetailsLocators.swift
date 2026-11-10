//
//  DetailsLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    func element(_ label: String) -> XCUIElement {
        descendants(matching: .any)[label].firstMatch
    }

    func menuButton(_ label: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    var moreActions: XCUIElement {
        scrollViews.buttons["More actions"].firstMatch
    }

    var toolbarMoreActions: XCUIElement {
        navigationBars.buttons.matching(NSPredicate(format: "label == 'More actions' AND enabled == true"))
            .firstMatch
    }

    var seriesTitle: XCUIElement {
        scrollViews.buttons.element(boundBy: 1)
    }

    var anyChapterRow: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chapter ' AND label CONTAINS ', •,'")).firstMatch
    }

    var statusAction: XCUIElement {
        buttons["Reading status"].firstMatch
    }

    var collectionsAction: XCUIElement {
        buttons["Collections"].firstMatch
    }

    var sortChapters: XCUIElement {
        buttons["Sort chapters"].firstMatch
    }

    var chapterPriority: XCUIElement {
        buttons["Chapter priority"].firstMatch
    }

    var chapterFilters: XCUIElement {
        buttons["Chapter filters"].firstMatch
    }

    var cancelButton: XCUIElement {
        alerts.buttons["Cancel"].firstMatch
    }
}

extension ScreenMapCase {
    func openFirstSeries() {
        tap(app.tab("Library"))
        tap(app.libraryCard)
        expect(app.libraryAction)
    }

    func dismissMenu() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
    }

    func reveal(_ element: XCUIElement, limit: Int = 30) {
        let height = app.frame.height
        var steps = 0

        while steps < limit {
            if element.exists {
                let y = element.frame.midY

                if y > height * 0.2 && y < height * 0.75 { return }

                drag(up: y >= height * 0.75)
            } else {
                drag(up: true)
            }

            steps += 1
        }
    }

    private func drag(up: Bool) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.7 : 0.35))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.35 : 0.7))
        from.press(forDuration: 0.05, thenDragTo: to)
    }

    func tapRevealed(_ element: XCUIElement) {
        reveal(element)
        tap(element)
    }
}
