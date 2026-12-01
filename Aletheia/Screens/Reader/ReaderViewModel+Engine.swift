//
//  ReaderViewModel+Engine.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI
import UIKit

extension ReaderViewModel: ReaderEngineEvents {
    func pageChanged(_ chapter: ReaderChapter, page: Int, total: Int) {
        track(chapter: chapter, page: page, total: total)
    }

    func chapterChanged(_ chapter: ReaderChapter, explicit: Bool) {
        work.enqueue { [weak self] in await self?.flush() }

        translation.clear()

        AccessibilityNotification.Announcement(
            String(localized: "Chapter \(ReadingFormat.number(chapter.number))")
        ).post()
    }

    func chapterFinished(_ chapter: ReaderChapter, pages: Int) {
        work.enqueue { [weak self] in await self?.complete(chapter, pages: pages) }
    }

    func tapped(at point: CGPoint) {
        handleTap(at: point)
    }

    func completeRequested() {
        work.enqueue { [weak self] in await self?.markCompleted() }
    }

    func gapExplained(_ gap: ReaderSeparatorModel.Gap) {
        explainingGap = .init(
            from: gap.from,
            to: gap.to,
            count: gap.count,
            sources: sources.names
        )
    }

    func pageSaved(_ result: Result<Void, Error>) {
        switch result {
        case .success:
            pageSave = .saved

        case .failure(let error):
            pageSave = .failed(Failure(error, fallback: "Couldn't Save Page"))
        }
    }

    func trackerRetried(_ service: String, on chapter: ReaderChapter.ID) {
        trackers.retry(service, on: chapter, mode: incognitoMode)
    }

    func panelBookmarked(_ page: ReaderPage, snapshot: UIImage?) {
        work.enqueue { [weak self] in await self?.bookmarkPanel(page, snapshot: snapshot) }
    }

    func textFindRequested(on page: ReaderPage) {
        onFindText?(page)
    }
}
