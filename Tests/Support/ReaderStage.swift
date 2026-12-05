//
//  ReaderStage.swift
//  Tests
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Testing
import UIKit

@testable import Aletheia

@MainActor
struct ReaderStage {
    let engine: ReaderEngine
    let controller: ReaderController
    let window: UIWindow
    let collection: UICollectionView
    let events = RecordingEngineEvents()

    init(
        chapters ids: [ReaderChapter.ID] = [1, 2, 3, 4, 5],
        mode: Orientation = .infinite,
        pages: FakePages = FakePages(count: 10)
    ) throws {
        var configuration = ReaderConfiguration()
        configuration.mode = mode
        engine = ReaderEngine(
            chapters: ids.map { ReaderChapter(id: $0, number: Double($0), title: "") },
            source: pages,
            configuration: configuration)
        controller = ReaderController(configuration: configuration)
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        engine.attach(controller)
        engine.host = events
        controller.view.layoutIfNeeded()
        collection = try #require(controller.view.subviews.first as? UICollectionView)
    }

    var sections: Int { collection.numberOfSections }

    func open(_ chapter: ReaderChapter.ID, page: Int) async {
        await engine.open(chapter, progress: nil, page: page)
        await engine.drainPreloads()
    }

    func visible() -> [String] {
        collection.layoutIfNeeded()
        return controller.visiblePages.map { "\($0.chapter):\($0.index)" }.sorted()
    }

    func separator(_ boundary: ReaderBoundary) -> ReaderSeparatorModel {
        engine.separator(for: boundary, direction: .forward)
    }
}
