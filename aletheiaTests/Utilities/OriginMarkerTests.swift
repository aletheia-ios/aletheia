//
//  OriginMarkerTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Testing
@testable import aletheia

@Suite("OriginMarker")
struct OriginMarkerTests {

    @Test
    func uniqueName() {
        let names = ["Atsumaru", "MangaDex"]

        let marker = OriginMarker.make(slug: "y1YN", name: "Atsumaru", among: names)

        #expect(marker == nil)
    }

    @Test
    func sharedName() {
        let names = ["Atsumaru", "Atsumaru", "MangaDex"]

        let first = OriginMarker.make(slug: "y1YN", name: "Atsumaru", among: names)
        let second = OriginMarker.make(slug: "Ockd", name: "Atsumaru", among: names)

        #expect(first == "y1YN")
        #expect(second == "Ockd")
    }

    @Test
    func longSlug() {
        let names = ["MangaDex", "MangaDex"]

        let marker = OriginMarker.make(
            slug: "32d76d19-8a05-4db0-9fc2-e0b0648fe9d0", name: "MangaDex", among: names)

        #expect(marker == "32d76d19...")
    }

    @Test
    func label() {
        let marked = OriginMarker.label("Atsumaru", marker: "y1YN")
        let plain = OriginMarker.label("Atsumaru", marker: nil)

        #expect(marked == "Atsumaru (y1YN)")
        #expect(plain == "Atsumaru")
    }
}
