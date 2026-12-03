//
//  PagePrefetcherTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Kingfisher
import Testing

@testable import Aletheia

@MainActor
@Suite("PagePrefetcher")
struct PagePrefetcherTests {

    @Test(arguments: [(5, 0), (7, 0), (4, 1), (2, 3), (8, 1), (10, 3)])
    func distance(index: Int, expected: Int) {
        let distance = PagePrefetcher.distance(of: index, from: 5..<8)

        #expect(distance == expected)
    }

    @Test(.timeLimit(.minutes(1)))
    @MainActor
    func teardownCancelsLoad() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HeldURLProtocol.self]
        let downloader = ImageDownloader(name: "held-\(UUID().uuidString)")
        downloader.sessionConfiguration = configuration
        downloader.downloadTimeout = 300
        let url = URL(string: "https://held.example/\(UUID().uuidString).png")!
        let page = ReaderPage(chapter: 1, index: 0, url: url)

        var prefetcher: PagePrefetcher? = PagePrefetcher(
            count: 1, width: 400, scale: 3, downloader: downloader)
        prefetcher?.update(visible: 0..<1, in: [page], revision: 0)

        for await started in HeldURLProtocol.started where started == url { break }
        prefetcher = nil
        for await stopped in HeldURLProtocol.stopped where stopped == url { break }

        let identifier = ReaderImage.processor(width: 400, scale: 3).identifier
        #expect(
            ReaderImage.cache.imageCachedType(forKey: url.cacheKey, processorIdentifier: identifier)
                == .none)
    }
}
