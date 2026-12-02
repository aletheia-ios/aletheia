//
//  ReaderImageTests.swift
//  Tests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import CoreGraphics
import Foundation
import Kingfisher
import Testing
@testable import Aletheia

@Suite("ReaderImage")
struct ReaderImageTests {

    @Test
    func keepsNoOriginal() {
        let options = KingfisherParsedOptionsInfo(
            ReaderImage.options(for: URL(string: "https://example.com/1.png")!, headers: [:], width: 400, scale: 3))

        #expect(!options.cacheOriginalImage)
        #expect(!options.forceRefresh)
    }

    @Test
    func reloadSkipsCache() {
        let url = URL(string: "https://example.com/1.png")!
        let normal = KingfisherParsedOptionsInfo(
            ReaderImage.options(for: url, headers: [:], width: 400, scale: 3))

        let reload = KingfisherParsedOptionsInfo(
            ReaderImage.options(for: url, headers: [:], width: 400, scale: 3, refresh: true))

        #expect(reload.forceRefresh)
        #expect(reload.processor.identifier == normal.processor.identifier)
    }

    @Test
    func targetsReaderCache() {
        let parsed = KingfisherParsedOptionsInfo(
            ReaderImage.options(for: URL(string: "https://example.com/1.png")!, headers: [:], width: 400, scale: 3))

        #expect(parsed.targetCache === ReaderImage.cache)
    }

    @Test
    func fileURLStaysInMemory() {
        let parsed = KingfisherParsedOptionsInfo(
            ReaderImage.options(for: URL(fileURLWithPath: "/var/mobile/page.png"), headers: [:], width: 400, scale: 3))

        #expect(parsed.cacheMemoryOnly)
    }

    @Test
    func remoteURLUsesDisk() {
        let parsed = KingfisherParsedOptionsInfo(
            ReaderImage.options(for: URL(string: "https://example.com/1.png")!, headers: [:], width: 400, scale: 3))

        #expect(!parsed.cacheMemoryOnly)
    }
}
