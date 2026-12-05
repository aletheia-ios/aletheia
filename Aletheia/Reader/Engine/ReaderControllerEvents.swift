//
//  ReaderControllerEvents.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

extension ReaderController {
    enum Position {
        case start
        case end
    }

    enum Origin {
        case reading
        case layout
    }
}

@MainActor
protocol ReaderControllerEvents: AnyObject {
    func visiblePageChanged(
        _ page: ReaderPage, index: Int, total: Int, origin: ReaderController.Origin)
    func needsChapter(at position: ReaderController.Position)
    func singleTap(at point: CGPoint)
    func zoomChanged(_ zoomed: Bool)
    func autoScrollEnded()
    func autoAdvanceProgressed(_ progress: Double)
    func canContinue() -> Bool
    func shareCaption(for chapter: ReaderChapter.ID) -> (title: String, subtitle: String)?
    func pageSaved(_ result: Result<Void, Error>)
    func bookmark(_ page: ReaderPage, snapshot: UIImage?)
    func findText(on page: ReaderPage)
    func separator(for boundary: ReaderBoundary, direction: ReadingDirection)
        -> ReaderSeparatorModel
    func separatorReached(_ boundary: ReaderBoundary, direction: ReadingDirection)
    func separatorRetry(_ boundary: ReaderBoundary)
    func separatorRetryTracker(_ boundary: ReaderBoundary, service: String)
    func separatorComplete()
    func separatorGap(_ gap: ReaderSeparatorModel.Gap)
}
