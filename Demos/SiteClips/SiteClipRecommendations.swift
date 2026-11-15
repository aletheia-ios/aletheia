//
//  SiteClipRecommendations.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipRecommendations: SiteClipCase {
    func testRecommendations() {
        launch(.populated, arguments: v4)
        tap(app.tab("Library"))
        tap(app.descendants(matching: .any).matching(identifier: "library.card").element(boundBy: 1))
        expect(app.libraryAction)
        reveal(app.text("Similar Titles"))

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))

        let header = app.text("Similar Titles")
        let right = header.coordinate(withNormalizedOffset: CGVector(dx: 1.4, dy: 7))
        let left = header.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 7))

        step("recommendations") {
            pause(8)

            for _ in 0..<3 {
                right.press(forDuration: 0.05, thenDragTo: left)
                pause(2)
            }

            header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 7)).tap()
            expect(app.text("Exact Matches"))
            expectAbsent(app.text("Searching"))
            pause(3)
        }
    }
}
