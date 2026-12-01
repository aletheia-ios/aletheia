//
//  ReaderEngineEvents.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import UIKit

@MainActor
protocol ReaderEngineEvents: AnyObject {
    func pageChanged(_ chapter: ReaderChapter, page: Int, total: Int)
    func chapterChanged(_ chapter: ReaderChapter, explicit: Bool)
    func chapterFinished(_ chapter: ReaderChapter, pages: Int)
    func tapped(at point: CGPoint)
    func completeRequested()
    func gapExplained(_ gap: ReaderSeparatorModel.Gap)
    func pageSaved(_ result: Result<Void, Error>)
    func trackerRetried(_ service: String, on chapter: ReaderChapter.ID)
    func panelBookmarked(_ page: ReaderPage, snapshot: UIImage?)
    func textFindRequested(on page: ReaderPage)
}
