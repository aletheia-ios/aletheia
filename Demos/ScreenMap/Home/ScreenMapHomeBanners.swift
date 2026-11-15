//
//  ScreenMapHomeBanners.swift
//  Demos
//
//  Created by Angelo Carasig on 10/11/2026.
//

import XCTest

final class ScreenMapHomeBanners: ScreenMapCase {
    private func banner(_ name: String, _ prefix: String, as id: String) {
        launch(.populated, arguments: ["-AletheiaDemoBanner", name])

tap(app.tab("Home"))
        capture(
            id,
            settledOn: app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch)
    }

    func testBackupNext() {
        banner("backup-next", "Next backup", as: "home.banner.backup-next")
    }

    func testBackupNotRunning() {
        banner("backup-not-running", "Backups aren't running", as: "home.banner.backup-not-running")
    }

    func testBackupOverdue() {
        banner("backup-overdue", "Backup is overdue", as: "home.banner.backup-overdue")
    }

    func testFailingSources() {
        banner("failing", "2 sources couldn't update", as: "home.banner.failing-sources")
    }

    func testFrozenCollections() {
        banner("frozen", "2 collections stopped updating", as: "home.banner.frozen-collections")
    }

    func testRelease() {
        banner("release", "Version ", as: "home.banner.release")
    }

    func testSourceUpdates() {
        banner("updates", "Updates ready for 2 sources", as: "home.banner.source-updates")
    }

    func testStalledTrackers() {
        banner("stalled", "2 series aren't syncing", as: "home.banner.stalled-trackers")
    }
}
