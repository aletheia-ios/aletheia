//
//  OnScreenTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI
import Testing

@testable import Aletheia

@Suite("OnScreen")
struct OnScreenTests {
    @Test func onScreenWhenSeen() {
        #expect(OnScreen.isOnScreen(appeared: true, scrolledOn: true, scene: .active) == true)
    }

    @Test func offBeforeAppearing() {
        #expect(OnScreen.isOnScreen(appeared: false, scrolledOn: true, scene: .active) == false)
    }

    @Test func offWhenScrolledOff() {
        #expect(OnScreen.isOnScreen(appeared: true, scrolledOn: false, scene: .active) == false)
    }

    @Test(arguments: [ScenePhase.inactive, .background])
    func offOutsideActiveScene(scene: ScenePhase) {
        #expect(OnScreen.isOnScreen(appeared: true, scrolledOn: true, scene: scene) == false)
    }
}
