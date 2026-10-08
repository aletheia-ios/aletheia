//
//  ReaderImageTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import CoreGraphics
import Kingfisher
import Testing
@testable import aletheia

@Suite("ReaderImage")
struct ReaderImageTests {

    @Test
    func keepsNoOriginal() {
        let options = KingfisherParsedOptionsInfo(ReaderImage.options(headers: [:], width: 400, scale: 3))

        #expect(!options.cacheOriginalImage)
        #expect(!options.forceRefresh)
    }

    @Test
    func reloadSkipsCache() {
        let normal = KingfisherParsedOptionsInfo(ReaderImage.options(headers: [:], width: 400, scale: 3))

        let reload = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, refresh: true))

        #expect(reload.forceRefresh)
        #expect(reload.processor.identifier == normal.processor.identifier)
    }
}
