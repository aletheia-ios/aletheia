//
//  ReaderCanvas.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

@MainActor
protocol ReaderCanvas: AnyObject {
    var visiblePages: Set<ReaderPage> { get }
    var landing: ReaderImage.Landing { get }

    func setOrder(_ value: [ReaderChapter.ID])
    func bypassCache(for chapterPages: [ReaderPage])
    func apply(_ chapterPages: [ReaderPage], for chapter: ReaderChapter.ID) async
    func remove(_ chapter: ReaderChapter.ID) async
    func clear() async
    func scroll(to chapter: ReaderChapter.ID, page index: Int, animated: Bool)
    @discardableResult func advance(by pages: Int) -> Bool
    func update(_ value: ReaderConfiguration)
    func startAutoScroll()
    func stopAutoScroll()
    func resetAutoAdvance()
    func reloadSeparators()
    func stopLoading()
    func pageCount(for chapter: ReaderChapter.ID) -> Int
}
