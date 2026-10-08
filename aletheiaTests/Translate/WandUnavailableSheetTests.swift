//
//  WandUnavailableSheetTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("WandUnavailableSheet.Reason")
struct WandUnavailableSheetTests {

    @Test
    func missing() {
        let detector = Compositor.Detector(network: ManifestServer(nil))

        let reason = WandUnavailableSheet.Reason(detector)

        #expect(reason == .missing)
    }

    @Test
    func downloading() {
        let detector = Compositor.Detector(network: ManifestServer(nil))
        detector.download()

        let reason = WandUnavailableSheet.Reason(detector)

        #expect(reason == .downloading)
    }
}
