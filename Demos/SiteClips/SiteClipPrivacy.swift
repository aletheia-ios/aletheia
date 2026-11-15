//
//  SiteClipPrivacy.swift
//  Demos
//
//  Created by Angelo Carasig on 12/11/2026.
//

import XCTest

final class SiteClipPrivacy: SiteClipCase {
    func testPrivacy() {
        launch(
            .populated,
            arguments: [
                "-reader.incognitoMode", "activityOnly", "-AletheiaDemoLock", "YES", "-AletheiaDemoBackupFolder", "YES",
            ])
        tap(app.tab("Library"))
        let unlock = app.buttons["Unlock"].firstMatch
        reveal(unlock, limit: 6)
        expect(app.buttons["Turn Off"])

        step("privacy") {
            pause(4)

            openDoor("Backup & Transfer")
            expect(app.text("Create Backup"))
            pause(4)

            tap(app.navigationBars.buttons.element(boundBy: 0))
            expect(app.door("Reader"))
            tap(app.tab("Library"))
            reveal(unlock, limit: 6)
            pause()
        }
    }
}
