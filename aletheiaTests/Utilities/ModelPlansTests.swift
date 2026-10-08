//
//  ModelPlansTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("ModelPlans")
final class ModelPlansTests {
    private let suiteName = "moe.aletheia.tests.\(UUID())"
    private let defaults: UserDefaults
    private let plans = FileManager.default.temporaryDirectory
        .appending(path: "plans-\(UUID())", directoryHint: .isDirectory)

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: plans)
    }

    private func seed() throws {
        try FileManager.default.createDirectory(
            at: plans.appending(path: "23H30/plan"), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 64).write(to: plans.appending(path: "23H30/plan/program"))
    }

    private var exists: Bool {
        FileManager.default.fileExists(atPath: plans.path(percentEncoded: false))
    }

    @Test
    func newInstall() throws {
        try seed()
        defaults.set("/old.app", forKey: Preferences.Key.modelPlansInstall)

        ModelPlans.sweep(plans, install: "/new.app", defaults: defaults)

        #expect(!exists)
        #expect(defaults.string(forKey: Preferences.Key.modelPlansInstall) == "/new.app")
    }

    @Test
    func sameInstall() throws {
        try seed()
        defaults.set("/app", forKey: Preferences.Key.modelPlansInstall)

        ModelPlans.sweep(plans, install: "/app", defaults: defaults)

        #expect(exists)
    }

    @Test
    func firstLaunch() throws {
        try seed()

        ModelPlans.sweep(plans, install: "/app", defaults: defaults)

        #expect(!exists)
        #expect(defaults.string(forKey: Preferences.Key.modelPlansInstall) == "/app")
    }
}
