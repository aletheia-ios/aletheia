//
//  ScreenMapSettingsTransfer.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapSettingsTransfer: ScreenMapCase {
    func testMove() {
        launch(.populated)

openDoor("Backup & Transfer")
        tap(app.text("Move Series"))
        capture("settings.move.from.populated", settledOn: app.text("Which source to move series off"))

        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS ' Series, ' AND enabled == true")).firstMatch)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'How to Move'")).firstMatch)
        capture("settings.move.mode.populated", settledOn: app.navigationBars.matching(
            NSPredicate(format: "identifier CONTAINS 'How to Move' OR label CONTAINS 'How to Move'")).firstMatch)

        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sources'")).firstMatch)
        capture("settings.move.to.populated", settledOn: app.text("Every entry is searched across the sources selected here."))
    }

    func testTrackerRestore() {
        launch(.populated, trackers: "anilist:absent,myanimelist:absent,mangabaka:absent")

openDoor("Backup & Transfer")
        tap(app.text("From a Tracker"))
        capture("settings.tracker-restore.no-accounts", settledOn: app.text("No Accounts Connected"))
    }
}
