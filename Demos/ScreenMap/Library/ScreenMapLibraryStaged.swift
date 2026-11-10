//
//  ScreenMapLibraryStaged.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapLibraryStaged: ScreenMapCase {
    func testError() {
        launch(.populated, fault: ["library"])
        tap(app.tab("Library"))
        capture("library.main.error", settledOn: app.text("Couldn't Load Library"))
    }

    func testActionFailure() {
        launch(.populated, fault: ["library-action"])
        tap(app.tab("Library"))
        expect(app.libraryCard)
        tap(app.editButton)
        expect(app.doneButton)
        app.libraryCard.tap()
        tap(app.buttons["Remove from Library"])
        tap(app.firstAlert.buttons.matching(NSPredicate(format: "label != 'Cancel'")).firstMatch)
        capture("library.action-failure.alert", settledOn: app.alerts["Couldn't Remove from Library"])
        tap(app.alerts.buttons["OK"])
    }
}
