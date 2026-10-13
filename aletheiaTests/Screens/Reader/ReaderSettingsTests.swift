//
//  ReaderSettingsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 10/10/2026.
//

import Testing
@testable import aletheia

@Suite("IncognitoMode")
struct IncognitoModeTests {

    @Test
    func switchedOn() {
        var mode = IncognitoMode.off

        mode.isOn = true

        #expect(mode == .full)
    }

    @Test(arguments: [IncognitoMode.activityOnly, .full])
    func switchedOff(from mode: IncognitoMode) {
        var mode = mode

        mode.isOn = false

        #expect(mode == .off)
    }

    @Test
    func switchedOnAgain() {
        var mode = IncognitoMode.activityOnly

        mode.isOn = true

        #expect(mode == .activityOnly)
    }

    @Test
    func keepsProgress() {
        var mode = IncognitoMode.full

        mode.keepsProgress = true

        #expect(mode == .activityOnly)
        #expect(mode.isOn)

        mode.keepsProgress = false

        #expect(mode == .full)
    }

    @Test
    func keepsProgressWhileOff() {
        var mode = IncognitoMode.off

        mode.keepsProgress = true

        #expect(mode == .off)
        #expect(!mode.keepsProgress)
    }
}
