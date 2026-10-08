//
//  SourceMigrationEntryTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Testing
@testable import aletheia

@Suite("OriginMigrationMode")
struct OriginMigrationModeTests {

    @Test(arguments: [
            (OriginMigrationMode.migrate, "Move", "Moving", "Moved"),
            (.copy, "Copy", "Copying", "Copied"),
        ])
    func labels(mode: OriginMigrationMode, label: String, progress: String, saved: String) {
        #expect(mode.label == label)
        #expect(mode.progressLabel == progress)
        #expect(mode.savedLabel == saved)
    }
}
