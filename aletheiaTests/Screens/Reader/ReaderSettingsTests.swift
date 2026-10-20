//
//  ReaderSettingsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 10/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("IncognitoMode")
struct IncognitoModeTests {

    @Test
    func switchedOn() {
        var mode = IncognitoMode.off

        mode.isOn = true

        #expect(mode == .strict)
    }

    @Test(arguments: [IncognitoMode.keepingProgress, .strict])
    func switchedOff(from mode: IncognitoMode) {
        var mode = mode

        mode.isOn = false

        #expect(mode == .off)
    }

    @Test
    func switchedOnAgain() {
        var mode = IncognitoMode.keepingProgress

        mode.isOn = true

        #expect(mode == .keepingProgress)
    }

    @Test
    func keepsProgress() {
        var mode = IncognitoMode.strict

        mode.keepsProgress = true

        #expect(mode == .keepingProgress)
        #expect(mode.isOn)

        mode.keepsProgress = false

        #expect(mode == .strict)
    }

    @Test
    func keepsProgressWhileOff() {
        var mode = IncognitoMode.off

        mode.keepsProgress = true

        #expect(mode == .off)
        #expect(!mode.keepsProgress)
    }

    @Test(arguments: [("activityOnly", IncognitoMode.keepingProgress), ("full", .strict)])
    func storedNames(stored: String, expected: IncognitoMode) throws {
        let suite = "test.incognito.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(stored, forKey: ReaderSettings.incognitoModeKey)

        let mode = ReaderSettings(defaults: defaults).incognitoMode

        #expect(mode == expected)
    }
}
