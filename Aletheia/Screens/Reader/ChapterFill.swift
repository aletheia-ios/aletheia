//
//  ChapterFill.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation
import Tagged

actor ChapterFill {
    private var rows: [ReaderChapter.ID: ChapterRecord.ID] = [:]

    func row(for chapter: ReaderChapter.ID) -> ChapterRecord.ID {
        Self.row(rows[chapter], for: chapter)
    }

    func set(_ row: ChapterRecord.ID, for chapter: ReaderChapter.ID) {
        rows[chapter] = Self.normalised(row, for: chapter)
    }

    static func row(_ filled: ChapterRecord.ID?, for chapter: ReaderChapter.ID) -> ChapterRecord.ID
    {
        filled ?? ChapterRecord.ID(rawValue: chapter)
    }

    static func normalised(_ row: ChapterRecord.ID, for chapter: ReaderChapter.ID) -> ChapterRecord
        .ID?
    {
        row.rawValue == chapter ? nil : row
    }
}
