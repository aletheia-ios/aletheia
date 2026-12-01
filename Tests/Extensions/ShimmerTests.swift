//
//  ShimmerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI
import Testing
@testable import Aletheia

@Suite("Shimmer")
struct ShimmerTests {
    @Test func runsWhenSeen() {
        #expect(Shimmer.paused(appeared: true, scrolledAway: false, scene: .active) == false)
    }

    @Test func pausedBeforeAppearing() {
        #expect(Shimmer.paused(appeared: false, scrolledAway: false, scene: .active) == true)
    }

    @Test func pausedWhenScrolledAway() {
        #expect(Shimmer.paused(appeared: true, scrolledAway: true, scene: .active) == true)
    }

    @Test(arguments: [ScenePhase.inactive, .background])
    func pausedOutsideActiveScene(scene: ScenePhase) {
        #expect(Shimmer.paused(appeared: true, scrolledAway: false, scene: scene) == true)
    }
}
