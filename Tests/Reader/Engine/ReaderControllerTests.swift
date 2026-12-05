//
//  ReaderControllerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Testing
import UIKit

@testable import Aletheia

@MainActor
@Suite("ReaderController", .serialized, .timeLimit(.minutes(1)))
struct ReaderControllerTests {

    @Test(arguments: [Orientation.infinite, .vertical, .leftToRight, .rightToLeft])
    func preloadKeepsPosition(mode: Orientation) async throws {
        let stage = try ReaderStage(mode: mode)

        await stage.open(3, page: 5)

        #expect(stage.visible().contains("3:5"))
        #expect(stage.engine.page == 5)
        #expect(stage.engine.current?.id == 3)
        #expect(stage.sections == 3)
    }

    @Test
    func preloadKeepsPositionLearningSizes() async throws {
        let stage = try ReaderStage(
            pages: FakePages(count: 10, sizes: [2: CGSize(width: 1000, height: 2000)]))

        await stage.open(3, page: 5)

        #expect(stage.visible().contains("3:5"))
        #expect(stage.engine.page == 5)
        #expect(stage.engine.current?.id == 3)
        #expect(stage.sections == 3)
    }

    @Test
    func trimKeepsPosition() async throws {
        let stage = try ReaderStage(chapters: [1, 2, 3, 4, 5, 6])
        await stage.open(4, page: 0)

        #expect(stage.sections == 3)

        stage.controller.scroll(to: 5, page: 0, animated: false)
        stage.controller.scrollViewDidEndScrollingAnimation(stage.collection)

        #expect(stage.engine.current?.id == 5)

        stage.controller.scroll(to: 5, page: 9, animated: false)
        await stage.engine.drainPreloads()

        #expect(stage.visible().contains("5:9"))
        #expect(stage.engine.current?.id == 5)
        #expect(stage.sections == 3)
        #expect(stage.controller.pageCount(for: 3) == 0)
        #expect(stage.controller.pageCount(for: 6) == 10)
    }

    @Test
    func layoutSwapKeepsPage() async throws {
        let stage = try ReaderStage()
        await stage.open(3, page: 5)
        var configuration = stage.engine.configuration

        configuration.mode = .leftToRight
        stage.engine.update(configuration)

        #expect(stage.visible() == ["3:5"])

        configuration.mode = .infinite
        stage.engine.update(configuration)

        #expect(stage.visible().contains("3:5"))
        #expect(stage.engine.configuration.mode == .infinite)
    }

    @Test
    func reloadKeepsPage() async throws {
        let stage = try ReaderStage()
        await stage.open(3, page: 5)

        await stage.engine.reload(3)
        await stage.engine.drainPreloads()

        #expect(stage.visible().contains("3:5"))
        #expect(stage.engine.page == 5)
        #expect(stage.engine.current?.id == 3)
        #expect(stage.sections == 3)
    }

    @Test
    func reloadDiscardingKeepsPage() async throws {
        let stage = try ReaderStage()
        await stage.open(3, page: 5)

        await stage.engine.reload(3, discardingNeighbours: true, bypassingCache: true)
        await stage.engine.drainPreloads()

        #expect(stage.visible().contains("3:5"))
        #expect(stage.engine.page == 5)
        #expect(stage.engine.current?.id == 3)
        #expect(stage.sections == 3)
    }

    @Test
    func boundaryFinishesOnce() async throws {
        let stage = try ReaderStage()
        await stage.open(3, page: 5)
        var finished: [String] = []
        stage.events.onChapterFinished = { chapter, pages in
            finished.append("\(chapter.id):\(pages)")
        }
        let path = IndexPath(item: stage.controller.pageCount(for: 3), section: 1)

        stage.controller.collectionView(
            stage.collection, willDisplay: UICollectionViewCell(), forItemAt: path)
        stage.controller.collectionView(
            stage.collection, willDisplay: UICollectionViewCell(), forItemAt: path)

        #expect(finished == ["3:10"])
        #expect(stage.separator(.after(3)).crossed)
    }

    @Test
    func preloadFailureShowsRetry() async throws {
        let stage = try ReaderStage(pages: FakePages(count: 10, failing: [4: 1]))
        await stage.open(3, page: 5)

        let failed =
            if case .failed = stage.separator(.after(3)).destination { true } else { false }
        #expect(failed)
        #expect(stage.sections == 2)

        stage.engine.retryNext(after: 3)
        await stage.engine.drainPreloads()

        #expect(stage.separator(.after(3)).destination == .chapter(number: 4, title: ""))
        #expect(stage.sections == 3)
        #expect(stage.visible().contains("3:5"))
    }

    @Test
    func advanceHopsChapter() async throws {
        let stage = try ReaderStage(
            chapters: [1, 2, 3], mode: .leftToRight, pages: FakePages(count: 5))
        await stage.open(2, page: 4)
        stage.collection.scrollToItem(
            at: IndexPath(item: 5, section: 1), at: .centeredHorizontally, animated: false)
        let engine = stage.engine

        engine.advance(forward: true)
        await until { engine.current?.id == 3 }

        #expect(engine.page == 0)
        #expect(stage.visible() == ["3:0"])
    }

    @Test
    func advanceStopsAtSeriesEnd() async throws {
        let stage = try ReaderStage(
            chapters: [1, 2, 3], mode: .leftToRight, pages: FakePages(count: 5))
        await stage.open(3, page: 4)
        stage.collection.scrollToItem(
            at: IndexPath(item: 5, section: 1), at: .centeredHorizontally, animated: false)

        #expect(!stage.controller.advance(by: 1))
        #expect(!stage.engine.canGoNext)
    }
}
