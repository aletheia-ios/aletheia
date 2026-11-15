//
//  ScreenMapSettingsLeftCollections.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapSettingsLeftCollections: ScreenMapCase {
    private func openMembers() {
        launch(.populated)

openDoor("Collections")
        tap(app.collectionViews.buttons.firstMatch)
        tap(app.text("Series"))
    }

    func testMembers() {
        openMembers()
        capture("settings.collections.members.populated", settledOn: app.text("Potion Witch"))

        app.swipeDown()
        tap(app.searchFields.firstMatch)
        app.typeText("zzzzqq")
        capture("settings.collections.members.no-results", settledOn: labelled("BEGINSWITH 'No Results'"))
    }

    func testSwipeRemove() {
        openMembers()
        expect(app.text("Potion Witch"))
        app.text("Potion Witch").swipeLeft()
        capture("settings.collections.members.swipe.shown", settledOn: app.buttons["Remove"].firstMatch)
        tap(app.buttons["Remove"].firstMatch)
        capture("settings.collections.members.remove.confirm", settledOn: app.alerts.firstMatch)
    }

    func testRebuild() {
        launch(.populated, arguments: ["-AletheiaDemoSmart", "YES"])

openDoor("Collections")
        tap(app.text("Rebuild Shelf"))
        tap(app.text("Rebuild Collection"))
        capture("settings.collections.rebuild.up-to-date", settledOn: app.text("Already Up to Date"))
    }

    func testRuleValue() {
        launch(.populated)

openDoor("Collections")
        tap(app.collectionViews.buttons.firstMatch)
        tap(app.text("Edit Filters"))
        tap(app.buttons["Group actions"])
        tap(app.buttons["Condition"])
        tap(app.buttons["Reading Status"].firstMatch)
        tap(app.buttons["Publication Status"].firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label IN {'Unknown', 'Ongoing', 'Completed', 'Hiatus', 'Cancelled'}")).firstMatch)
        capture("settings.collections.rules.value.shown", settledOn: app.buttons["Hiatus"].firstMatch)
    }
}
