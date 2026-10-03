//
//  AutoAdvancerTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("AutoAdvancer")
struct AutoAdvancerTests {

    @Test(arguments: [(0.0, 1.0), (-5.0, 1.0), (4.0, 4.0), (10.0, 10.0), (60.0, 10.0)])
    func clamp(requested: TimeInterval, expected: TimeInterval) {
        let interval = AutoAdvancer.clamp(requested)

        #expect(interval == expected)
    }
}
