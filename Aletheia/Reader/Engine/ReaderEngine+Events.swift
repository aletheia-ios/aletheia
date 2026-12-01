//
//  ReaderEngine+Events.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit

extension ReaderEngine: ReaderControllerEvents {
    func needsChapter(at position: ReaderController.Position) {
        preloader.request(position, from: current)
    }

    func singleTap(at point: CGPoint) {
        onSingleTap?(point)
    }

    func zoomChanged(_ zoomed: Bool) {
        isZoomed = zoomed
    }

    func autoScrollEnded() {
        isAutoScrolling = false
        autoAdvanceProgress = 1
    }

    func autoAdvanceProgressed(_ progress: Double) {
        autoAdvanceProgress = progress
    }

    func canContinue() -> Bool {
        canGoNext
    }

    func shareCaption(for id: ReaderChapter.ID) -> (title: String, subtitle: String)? {
        let number = order.chapter(id)?.number
        return (series, number.map { "Chapter \($0.formatted())" } ?? "")
    }

    func pageSaved(_ result: Result<Void, Error>) {
        onPageSaved?(result)
    }

    func bookmark(_ page: ReaderPage, snapshot: UIImage?) {
        onBookmarkPanel?(page, snapshot)
    }

    func findText(on page: ReaderPage) {
        onFindText?(page)
    }

    func separatorReached(_ boundary: ReaderBoundary, direction: ReadingDirection) {
        guard !runner.closed else { return }

        if case .after(let id) = boundary,
            direction == .forward,
            board.cross(id),
            let chapter = order.chapter(id)
        {
            canvas?.reloadSeparators()
            onChapterFinished?(chapter, canvas?.pageCount(for: id) ?? 0)
        }

        preloader.request(direction == .forward ? .end : .start, from: current)
    }

    func separatorRetry(_ boundary: ReaderBoundary) {
        guard case .after(let chapter) = boundary else { return }
        retryNext(after: chapter)
    }

    func separatorRetryTracker(_ boundary: ReaderBoundary, service: String) {
        guard case .after(let chapter) = boundary else { return }
        onRetryTracker?(chapter, service)
    }

    func separatorComplete() {
        onMarkCompleted?()
    }

    func separatorGap(_ gap: ReaderSeparatorModel.Gap) {
        onExplainGap?(gap)
    }
}

// MARK: - NavigationRunner

extension ReaderEngine {
    func navigationBegan() {
        preloader.cancel()
        isLoading = true
    }

    func navigationSucceeded() {
        error = nil
    }

    func navigationFailed(_ reason: ReaderError) {
        error = reason
    }

    func navigationEnded(failed: Bool) {
        isLoading = false

        if !failed, let current { onPageChanged?(current, page, pageCount) }

        preloader.request(.end, from: current)
        preloader.request(.start, from: current)
    }
}
