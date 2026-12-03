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
import UIKit

@testable import Aletheia

@Suite("ReaderImage")
struct ReaderImageTests {

    @Test
    func keepsNoOriginal() {
        let options = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: false))

        #expect(!options.cacheOriginalImage)
        #expect(!options.forceRefresh)
    }

    @Test
    func reloadSkipsCache() {
        let normal = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: false))

        let reload = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: false, refresh: true))

        #expect(reload.forceRefresh)
        #expect(reload.processor.identifier == normal.processor.identifier)
    }

    @Test
    func targetsReaderCache() {
        let parsed = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: false))

        #expect(parsed.targetCache === ReaderImage.cache)
    }

    @Test
    func fileURLStaysInMemory() {
        let parsed = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: true))

        #expect(parsed.cacheMemoryOnly)
    }

    @Test
    func remoteURLUsesDisk() {
        let parsed = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: false))

        #expect(!parsed.cacheMemoryOnly)
    }
}

@MainActor
@Suite("ReaderImageRelease", .serialized)
struct ReaderImageReleaseTests {
    private static var id: String { ReaderImage.processor(width: 400, scale: 3).identifier }

    private func image() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10), format: format).image {
            context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        }
    }

    private func page(_ number: Int) -> ReaderPage {
        ReaderPage(
            chapter: 1, index: number - 1, url: URL(string: "https://example.com/\(number).png")!)
    }

    private func privateCache() -> ImageCache {
        ImageCache(name: "release-\(UUID().uuidString)")
    }

    private func engine(images: ImageCache, host: RecordingEngineEvents) -> ReaderEngine {
        let engine = ReaderEngine(
            chapters: [
                ReaderChapter(id: 1, number: 1, title: ""),
                ReaderChapter(id: 2, number: 2, title: ""),
            ],
            source: FakePages(count: 5),
            configuration: ReaderConfiguration(),
            images: images)
        engine.host = host
        return engine
    }

    @Test
    func memoryWarningEmptiesBoth() {
        ImageCache.default.store(
            image(), forKey: "warn-default", processorIdentifier: Self.id, toDisk: false)
        ReaderImage.cache.store(
            image(), forKey: "warn-reader", processorIdentifier: Self.id, toDisk: false)

        NotificationCenter.default.post(
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil)

        #expect(
            ImageCache.default.imageCachedType(forKey: "warn-default", processorIdentifier: Self.id)
                == .none)
        #expect(
            ReaderImage.cache.imageCachedType(forKey: "warn-reader", processorIdentifier: Self.id)
                == .none)
    }

    @Test
    func releaseKeepsLanding() {
        let cache = privateCache()
        let pages = [page(1), page(2), page(3)]
        for item in pages {
            cache.store(
                image(), forKey: item.url.cacheKey, processorIdentifier: Self.id, toDisk: false)
        }

        ReaderImage.release(
            keeping: ReaderImage.Landing(urls: [pages[0].url], width: 400, scale: 3), in: cache)

        #expect(
            cache.imageCachedType(forKey: pages[0].url.cacheKey, processorIdentifier: Self.id)
                == .memory)
        #expect(
            cache.imageCachedType(forKey: pages[1].url.cacheKey, processorIdentifier: Self.id)
                == .none)
        #expect(
            cache.imageCachedType(forKey: pages[2].url.cacheKey, processorIdentifier: Self.id)
                == .none)

        let options = KingfisherParsedOptionsInfo(
            ReaderImage.options(headers: [:], width: 400, scale: 3, local: false))
        #expect(
            cache.retrieveImageInMemoryCache(forKey: pages[0].url.cacheKey, options: options) != nil
        )
    }

    @Test
    func closeKeepsRememberedLanding() {
        let cache = privateCache()
        let pages = [page(1), page(2)]
        for item in pages {
            cache.store(
                image(), forKey: item.url.cacheKey, processorIdentifier: Self.id, toDisk: false)
        }
        let host = RecordingEngineEvents()
        let engine = engine(images: cache, host: host)

        do {
            let canvas = FakeCanvas()
            canvas.landing = ReaderImage.Landing(urls: [pages[0].url], width: 400, scale: 3)
            engine.attach(canvas: canvas)
            engine.visiblePageChanged(pages[0], index: 0, total: 5, origin: .reading)
        }

        engine.close()

        #expect(
            cache.imageCachedType(forKey: pages[0].url.cacheKey, processorIdentifier: Self.id)
                == .memory)
        #expect(
            cache.imageCachedType(forKey: pages[1].url.cacheKey, processorIdentifier: Self.id)
                == .none)
    }

    @Test
    func closeStopsLoadingBeforeRelease() {
        let cache = privateCache()
        let pages = [page(1), page(2)]
        cache.store(
            image(), forKey: pages[0].url.cacheKey, processorIdentifier: Self.id, toDisk: false)
        let engine = engine(images: cache, host: RecordingEngineEvents())
        let canvas = FakeCanvas()
        canvas.landing = ReaderImage.Landing(urls: [pages[0].url], width: 400, scale: 3)
        canvas.onStopLoading = {
            cache.store(
                image(), forKey: pages[1].url.cacheKey, processorIdentifier: Self.id, toDisk: false)
        }
        engine.attach(canvas: canvas)

        engine.close()

        #expect(
            cache.imageCachedType(forKey: pages[1].url.cacheKey, processorIdentifier: Self.id)
                == .none)
        #expect(
            cache.imageCachedType(forKey: pages[0].url.cacheKey, processorIdentifier: Self.id)
                == .memory)
        #expect(canvas.stoppedLoading == 1)
    }

    @Test
    func secondCloseLeavesFirstPageOnDisk() async throws {
        let cache = privateCache()
        let pages = [page(1), page(2)]
        try await cache.store(
            image(), forKey: pages[0].url.cacheKey, processorIdentifier: Self.id, toDisk: true)
        try await cache.store(
            image(), forKey: pages[1].url.cacheKey, processorIdentifier: Self.id, toDisk: false)

        let hostA = RecordingEngineEvents()
        var changes: [ReaderChapter.ID] = []
        hostA.onPageChanged = { chapter, _, _ in changes.append(chapter.id) }
        let engineA = engine(images: cache, host: hostA)
        let engineB = engine(images: cache, host: RecordingEngineEvents())

        let canvasA = FakeCanvas()
        canvasA.landing = ReaderImage.Landing(urls: [pages[0].url], width: 400, scale: 3)
        let canvasB = FakeCanvas()
        canvasB.landing = ReaderImage.Landing(urls: [pages[1].url], width: 400, scale: 3)
        engineA.attach(canvas: canvasA)
        engineB.attach(canvas: canvasB)

        engineB.close()

        #expect(
            cache.imageCachedType(forKey: pages[1].url.cacheKey, processorIdentifier: Self.id)
                == .memory)
        #expect(
            cache.imageCachedType(forKey: pages[0].url.cacheKey, processorIdentifier: Self.id)
                == .disk)

        engineA.visiblePageChanged(pages[0], index: 0, total: 5, origin: .reading)

        #expect(changes == [1])
        withExtendedLifetime(canvasA) {}
    }
}
