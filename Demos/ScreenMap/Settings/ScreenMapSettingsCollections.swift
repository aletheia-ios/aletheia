//
//  ScreenMapSettingsCollections.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsCollections: ScreenMapCase {
    func testNew() {
        launch(.populated)

openDoor("Collections")
        tap(app.buttons["New Collection"])
        capture("settings.collections.new.empty", settledOn: app.textFields["Name"])
    }

    func testList() {
        launch(.populated)

createCollection("Weekend")
        addCollection("Commute")
        capture("settings.collections.populated", settledOn: app.text("Commute"))

        tap(app.buttons["Edit"])
        capture("settings.collections.editing", settledOn: app.buttons["Done"])
        tap(app.buttons["Done"])

        app.text("Commute").swipeLeft()
        tap(app.buttons["Delete"].firstMatch)
        capture("settings.collections.delete.confirm", settledOn: app.alerts.firstMatch)
        tap(app.alertCancel)
    }

    func testDetailAndForm() {
        launch(.populated)

createCollection()
        tap(app.text("Weekend"))
        capture("settings.collections.detail.populated", settledOn: app.text("Edit Filters"))

        tap(app.text("No description"))
        capture("settings.collections.edit-form.populated", settledOn: app.navigationBars["Edit Collection"])
    }

    func testMembersEmpty() {
        launch(.populated)

createCollection()
        tap(app.text("Weekend"))
        tap(app.text("Series"))
        capture("settings.collections.members.empty", settledOn: app.text("No Series"))
    }

    func testRulesEmpty() {
        launch(.populated)

createCollection()
        tap(app.text("Weekend"))
        tap(app.text("Edit Filters"))
        capture("settings.collections.rules.empty", settledOn: app.navigationBars.firstMatch)
    }

    func testRuleMenus() {
        launch(.populated)

createCollection()
        tap(app.text("Weekend"))
        tap(app.text("Edit Filters"))
        tap(app.buttons["How these conditions combine"])
        capture("settings.collections.rules.group-op.shown", settledOn: app.buttons["Any of the following"].firstMatch)
        app.navigationBars["Smart Filters"].tap()

        tap(app.buttons["Group actions"])
        capture("settings.collections.rules.group-actions.shown", settledOn: app.buttons["Condition"])
        tap(app.buttons["Condition"])
        tap(app.buttons["Group actions"])
        tap(app.buttons["Condition"])
        capture("settings.collections.rules.populated", settledOn: app.buttons["Remove condition"].firstMatch)

        tap(app.buttons["Reading Status"].firstMatch)
        capture("settings.collections.rules.field.shown", settledOn: app.buttons["Publication Status"].firstMatch)
        app.navigationBars["Smart Filters"].tap()

        tap(app.buttons["is"].firstMatch)
        capture("settings.collections.rules.comparator.shown", settledOn: app.buttons["is not"].firstMatch)
    }
}
