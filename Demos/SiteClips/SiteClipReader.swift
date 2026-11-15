//
//  SiteClipReader.swift
//  Demos
//
//  Created by Angelo Carasig on 11/11/2026.
//

import XCTest

final class SiteClipReader: SiteClipCase {
    func testReader() {
        openReader()
        expect(app.readerPosition)
        expectAbsent(app.tapZoneMark)

        if app.readerSettings.isHittable {
            app.readerCenter.tap()
            expectAbsent(app.readerSettings)
        }

        step("reader") {
            pause()
            app.readerCenter.tap()
            expect(app.readerSettings)
            pause(4)

            app.readerCenter.tap()
            expectAbsent(app.readerSettings)
            pause()
        }
    }
}
