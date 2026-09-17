//
//  ReaderEngineTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 17/9/2026.
//

import Testing
@testable import aletheia

@MainActor
@Suite("ReaderEngine starting page")
struct ReaderEngineTests {
    @Test
    func requestedPage() {
        #expect(ReaderEngine.startingPage(requested: 7, progress: 0.5, of: 20) == 7)
        #expect(ReaderEngine.startingPage(requested: -2, progress: 0.5, of: 20) == 0)
        #expect(ReaderEngine.startingPage(requested: 40, progress: 0.5, of: 20) == 19)
    }

    @Test
    func progressFallback() {
        let page = ReaderEngine.startingPage(requested: nil, progress: 0.5, of: 20)
        #expect(page == ReaderEngine.startingPage(progress: 0.5, of: 20))
    }
}
