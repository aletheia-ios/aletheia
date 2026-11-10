//
//  ScreenMapStatePhotos.swift
//  Demos
//
//  Created by Angelo Carasig on 8/11/2026.
//

import XCTest

final class ScreenMapStatePhotosSaved: ScreenMapCase {
    func testSaved() {
        openReader()
        expect(app.readerPosition)
        app.readerCenter.press(forDuration: 1)
        tap(app.menuItem("Save"))
        capture("reader.save-result.saved", settledOn: app.alerts["Saved to Photos"])
    }
}
