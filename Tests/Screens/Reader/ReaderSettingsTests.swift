//
//  ReaderSettingsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 10/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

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

@Suite("ReaderSettings")
struct ReaderSettingsTests {

    @Test(arguments: [
        "reader.dim", "reader.grayscale", "reader.warmth", "reader.keepScreenOn",
        "reader.chromeTint",
        "reader.horizontalPadding", "reader.autoScrollSpeed", "reader.autoAdvanceInterval",
        "reader.prefetchCount", "reader.tapZone", "reader.tapZonesReversed",
    ])
    func roundTrips(key: String) throws {
        let suite = "test.reader.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ReaderSettings(defaults: defaults)

        switch key {
        case "reader.dim":
            #expect(settings.dim == 0)
            settings.dim = 0.3
            #expect(defaults.double(forKey: key) == 0.3)
            #expect(settings.dim == 0.3)
        case "reader.grayscale":
            #expect(!settings.grayscale)
            settings.grayscale = true
            #expect(defaults.bool(forKey: key))
            #expect(settings.grayscale)
        case "reader.warmth":
            #expect(settings.warmth == 0)
            settings.warmth = 0.2
            #expect(defaults.double(forKey: key) == 0.2)
            #expect(settings.warmth == 0.2)
        case "reader.keepScreenOn":
            #expect(!settings.keepScreenOn)
            settings.keepScreenOn = true
            #expect(defaults.bool(forKey: key))
            #expect(settings.keepScreenOn)
        case "reader.chromeTint":
            #expect(settings.chromeTint == ReaderConfiguration.Defaults.chromeTint)
            settings.chromeTint = 0.6
            #expect(defaults.double(forKey: key) == 0.6)
            #expect(settings.chromeTint == 0.6)
        case "reader.horizontalPadding":
            #expect(settings.horizontalPadding == 0)
            settings.horizontalPadding = 24
            #expect(defaults.double(forKey: key) == 24)
            #expect(settings.horizontalPadding == 24)
        case "reader.autoScrollSpeed":
            #expect(settings.autoScrollSpeed == ReaderConfiguration.Defaults.autoScrollSpeed)
            settings.autoScrollSpeed = 400
            #expect(defaults.double(forKey: key) == 400)
            #expect(settings.autoScrollSpeed == 400)
            defaults.set(2_000.0, forKey: key)
            #expect(settings.autoScrollSpeed == ReaderConfiguration.Defaults.maxAutoScrollSpeed)
            defaults.set(10.0, forKey: key)
            #expect(settings.autoScrollSpeed == ReaderConfiguration.Defaults.minAutoScrollSpeed)
        case "reader.autoAdvanceInterval":
            #expect(
                settings.autoAdvanceInterval == ReaderConfiguration.Defaults.autoAdvanceInterval)
            settings.autoAdvanceInterval = 7
            #expect(defaults.double(forKey: key) == 7)
            #expect(settings.autoAdvanceInterval == 7)
            defaults.set(60.0, forKey: key)
            #expect(
                settings.autoAdvanceInterval == ReaderConfiguration.Defaults.maxAutoAdvanceInterval)
            defaults.set(0.0, forKey: key)
            #expect(
                settings.autoAdvanceInterval == ReaderConfiguration.Defaults.minAutoAdvanceInterval)
        case "reader.prefetchCount":
            #expect(settings.prefetchCount == ReaderConfiguration.Defaults.prefetchCount)
            settings.prefetchCount = 6
            #expect(defaults.integer(forKey: key) == 6)
            #expect(settings.prefetchCount == 6)
            defaults.set(40, forKey: key)
            #expect(settings.prefetchCount == ReaderConfiguration.Defaults.maxPrefetchCount)
            defaults.set(0, forKey: key)
            #expect(settings.prefetchCount == ReaderConfiguration.Defaults.minPrefetchCount)
        case "reader.tapZone":
            #expect(settings.tapZone == .edge)
            settings.tapZone = .kindle
            #expect(defaults.string(forKey: key) == "kindle")
            #expect(settings.tapZone == .kindle)
            defaults.set("unknown", forKey: key)
            #expect(settings.tapZone == .edge)
        case "reader.tapZonesReversed":
            #expect(!settings.tapZonesReversed)
            settings.tapZonesReversed = true
            #expect(defaults.bool(forKey: key))
            #expect(settings.tapZonesReversed)
        default:
            Issue.record("unknown key \(key)")
        }
    }
}
