//
//  ImageCacheLimitTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/11/2026.
//

import Kingfisher
import Testing
@testable import Aletheia

@Suite("ImageCacheLimit")
struct ImageCacheLimitTests {

    @Test
    func capsMemoryCache() {
        AletheiaApp.configureImageCache()

        #expect(ImageCache.default.memoryStorage.config.totalCostLimit == 160 * 1024 * 1024)
    }
}
