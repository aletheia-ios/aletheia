//
//  SourcesLocators.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

extension XCUIApplication {
    var listRow: XCUIElement {
        buttons.matching(NSPredicate(format: "label CONTAINS 'sources.aletheia.moe'")).firstMatch
    }

    var installGlyph: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Install ' OR label BEGINSWITH 'Update '")).firstMatch
    }

    var searchInput: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Search'")).firstMatch
    }

    var refreshListButton: XCUIElement {
        navigationBars.buttons["Check for Updates"].firstMatch
    }

    var noResults: XCUIElement {
        staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No Results'")).firstMatch
    }

    func sourceRow(named name: String) -> XCUIElement {
        descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'sources.row' AND label CONTAINS %@", name)).firstMatch
    }

    var sourceRow: XCUIElement {
        descendants(matching: .any)["sources.row"].firstMatch
    }

    var sourceRowMore: XCUIElement {
        descendants(matching: .any).matching(identifier: "sources.row").firstMatch.buttons["More"].firstMatch
    }

    var sourceListsButton: XCUIElement {
        navigationBars.buttons["Source Lists"].firstMatch
    }

    var alertCancel: XCUIElement {
        buttons["Cancel"].firstMatch
    }

    var alertOK: XCUIElement {
        buttons["OK"].firstMatch
    }

    var sourceSearchButton: XCUIElement {
        navigationBars.buttons["Search"].firstMatch
    }

    var moreMenu: XCUIElement {
        navigationBars.buttons["More"].firstMatch
    }

    var updateAllButton: XCUIElement {
        navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Update '")).firstMatch
    }

    var installAction: XCUIElement {
        buttons.matching(NSPredicate(format: "label IN {'Install', 'Update'}")).firstMatch
    }
}

extension ScreenMapCase {
    func openLists() {
        tap(app.tab("Sources"))
        tap(app.sourceListsButton)
    }

    func submitListAddress(_ address: String) {
        tap(app.navigationBars.buttons["Add Source List"].firstMatch)
        let field = app.textFields.firstMatch
        tap(field)
        field.typeText(address)
        tap(app.buttons["Continue"].firstMatch)
    }

    func addOfficialList() {
        openLists()
        submitListAddress("https://sources.aletheia.moe/main/index.json")
        expect(app.text("PUBLISHED BY"))
        let adds = app.buttons.matching(NSPredicate(format: "label == 'Add Source List'"))
        adds.element(boundBy: adds.count - 1).tap()
        expect(app.listRow)
    }

    func backToSources() {
        for _ in 0..<3 where !app.navigationBars["Sources"].exists {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        expect(app.navigationBars["Sources"])
    }

    func filterScreen(_ text: String) {
        if !app.searchFields.firstMatch.exists { app.swipeDown() }

        tap(app.searchFields.firstMatch)
        app.searchFields.firstMatch.typeText(text)
    }

    func openInstallSheet(of name: String? = nil) {
        addOfficialList()
        tap(app.listRow)

        guard let name else { return tap(app.installGlyph) }

        tap(app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", name)).firstMatch)
    }
}
