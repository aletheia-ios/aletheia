//
//  RecordingEngineEvents.swift
//  Tests
//
//  Created by Angelo Carasig on 2/12/2026.
//

import UIKit

@testable import Aletheia

@MainActor
final class RecordingEngineEvents: ReaderEngineEvents {
    var onPageChanged: ((ReaderChapter, Int, Int) -> Void)?
    var onChapterChanged: ((ReaderChapter, Bool) -> Void)?
    var onChapterFinished: ((ReaderChapter, Int) -> Void)?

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
