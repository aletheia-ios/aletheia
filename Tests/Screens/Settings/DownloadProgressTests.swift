//
//  DownloadProgressTests.swift
//  Tests
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Foundation
import SwiftUI
import Testing

@testable import Aletheia

@Suite("Download progress")
struct DownloadProgressTests {
    private let base = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test
    func glideIsTimeSinceLastUpdate() {
        #expect(abs(DownloadProgress.glide(since: base, at: base + 0.4) - 0.4) < 1e-9)
    }

    @Test
    func glideIsCappedAtOneSecond() {
        #expect(DownloadProgress.glide(since: base, at: base + 5) == 1)
        #expect(DownloadProgress.glide(since: base, at: base + 1) == 1)
    }

    @Test
    func firstUpdateGlidesFromAppearance() {
        #expect(abs(DownloadProgress.glide(since: base, at: base + 0.25) - 0.25) < 1e-9)
        #expect(DownloadProgress.glide(since: base, at: base - 2) == 0)
    }

    @Test
    func noAnimationWithReduceMotion() {
        #expect(DownloadProgress.animation(glide: 0.5, reduceMotion: true) == nil)
        #expect(
            DownloadProgress.animation(glide: 0.5, reduceMotion: false) == .linear(duration: 0.5))
    }
}
