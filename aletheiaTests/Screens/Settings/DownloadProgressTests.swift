//
//  DownloadProgressTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("DownloadProgress")
struct DownloadProgressTests {
    @Test
    func midpoint() {
        #expect(DownloadProgress.interpolated(from: 100, to: 300, elapsed: 0.5, over: 1) == 200)
    }

    @Test
    func holdsAtTarget() {
        #expect(DownloadProgress.interpolated(from: 100, to: 300, elapsed: 5, over: 1) == 300)
    }

    @Test
    func noGlide() {
        #expect(DownloadProgress.interpolated(from: 100, to: 300, elapsed: 0, over: 0) == 300)
    }
}
