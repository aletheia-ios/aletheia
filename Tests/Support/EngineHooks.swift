//
//  EngineHooks.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import UIKit
@testable import Aletheia

@MainActor
final class EngineHooks: ReaderEngineEvents {
    private static var held: [ObjectIdentifier: EngineHooks] = [:]

    var onPageChanged: ((ReaderChapter, Int, Int) -> Void)?
    var onChapterChanged: ((ReaderChapter, Bool) -> Void)?
    var onChapterFinished: ((ReaderChapter, Int) -> Void)?

    static func of(_ engine: ReaderEngine) -> EngineHooks {
        if let hooks = engine.host as? EngineHooks { return hooks }
        let hooks = EngineHooks()
        held[ObjectIdentifier(engine)] = hooks
        engine.host = hooks
        return hooks
    }

    func pageChanged(_ chapter: ReaderChapter, page: Int, total: Int) {
        onPageChanged?(chapter, page, total)
    }

    func chapterChanged(_ chapter: ReaderChapter, explicit: Bool) {
        onChapterChanged?(chapter, explicit)
    }

    func chapterFinished(_ chapter: ReaderChapter, pages: Int) {
        onChapterFinished?(chapter, pages)
    }

    func tapped(at point: CGPoint) {}

    func completeRequested() {}

    func gapExplained(_ gap: ReaderSeparatorModel.Gap) {}

    func pageSaved(_ result: Result<Void, Error>) {}

    func trackerRetried(_ service: String, on chapter: ReaderChapter.ID) {}

    func panelBookmarked(_ page: ReaderPage, snapshot: UIImage?) {}

    func textFindRequested(on page: ReaderPage) {}
}

extension ReaderEngine {
    var onPageChanged: ((ReaderChapter, Int, Int) -> Void)? {
        get { EngineHooks.of(self).onPageChanged }
        set { EngineHooks.of(self).onPageChanged = newValue }
    }

    var onChapterChanged: ((ReaderChapter, Bool) -> Void)? {
        get { EngineHooks.of(self).onChapterChanged }
        set { EngineHooks.of(self).onChapterChanged = newValue }
    }

    var onChapterFinished: ((ReaderChapter, Int) -> Void)? {
        get { EngineHooks.of(self).onChapterFinished }
        set { EngineHooks.of(self).onChapterFinished = newValue }
    }
}
