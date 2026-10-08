//
//  Compositor+DetectorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("Compositor.Detector")
struct CompositorDetectorTests {

    @Test
    func flagsOtherContract() async {
        let detector = Compositor.Detector(
            network: ManifestServer(
                #"{"version": "x", "base": "https://models.test/", "files": [], "contract": "aletheia.panel-detector/2"}"#
            ))

        await detector.refresh()

        #expect(detector.errorMessage == "Update \(Constants.App.name) to use this model.")
        #expect(detector.available == nil)
        #expect(!detector.hasUpdate)
    }

    @Test
    func quietWhenOffline() async {
        let detector = Compositor.Detector(network: ManifestServer(nil))

        await detector.refresh()

        #expect(detector.errorMessage == nil)
    }

    @Test
    func readsPointer() async {
        let detector = Compositor.Detector(
            network: ManifestServer(
                #"{"version": "2026.10.08", "base": "https://models.test/", "files": [{"path": "Manifest.json", "bytes": 1071, "sha256": "00"}], "contract": "aletheia.panel-detector/1"}"#
            ))

        await detector.refresh()

        #expect(detector.available?.bytes == 1071)
        #expect(detector.errorMessage == nil)
    }
}
