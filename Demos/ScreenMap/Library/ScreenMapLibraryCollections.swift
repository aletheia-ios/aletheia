//
//  ScreenMapLibraryCollections.swift
//  Demos
//
//  Created by Angelo Carasig on 7/11/2026.
//

import XCTest

final class ScreenMapLibraryCollections: ScreenMapCase {
    private func openHopper() {
        launch(.populated)

        tap(app.tab("Library"))
        expect(app.libraryCard)

        tap(app.hopperPicker)
        expect(app.navigationBars["Collections"])
    }

    func testPicker() {
        openHopper()

        capture("library.hopper.picker.populated", settledOn: app.buttons["New Collection"])
    }

    func testEditing() {
        openHopper()

        tap(app.navigationBars["Collections"].buttons["Edit"])
        capture("library.hopper.picker.editing", settledOn: app.navigationBars["Collections"].buttons["Done"])
    }

    func testNewForm() {
        openHopper()

        tap(app.buttons["New Collection"])
        expect(app.keyboards.firstMatch)
        capture("library.collection-form.new", settledOn: app.textFields["Name"])
    }

    func testReservedName() {
        openHopper()

        tap(app.buttons["New Collection"])
        tap(app.textFields["Name"])
        app.textFields["Name"].typeText("Uncategorised")
        capture("library.collection-form.reserved-name", settledOn: app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'is used by the library itself'")).firstMatch)
    }

    private func pick(_ menu: String, _ item: String) {
        launch(.populated)

        tap(app.tab("Library"))
        expect(app.libraryCard)

        tap(app.editButton)
        expect(app.doneButton)

        app.libraryCard.tap()
        tap(app.buttons[menu])
        tap(app.any(item))
    }

    func testPickerAdd() {
        pick("Collections", "Add to Collection")

        capture("library.collection-picker.add", settledOn: app.buttons["Cancel"])
    }

    func testPickerRemoveEmpty() {
        pick("Collections", "Remove from Collection")

        capture("library.collection-picker.remove-empty", settledOn: app.staticTexts["Not in Any Collection"])
    }

    func testPickerRemove() {
        launch(.populated)

        tap(app.tab("Library"))
        expect(app.libraryCard)

        tap(app.sectionFold)
        expect(app.collapsedSection)

        tap(app.editButton)
        expect(app.doneButton)

        app.libraryCard.tap()
        tap(app.buttons["Collections"])
        tap(app.any("Remove from Collection"))
        capture("library.collection-picker.remove", settledOn: app.buttons["Cancel"])
    }
}
