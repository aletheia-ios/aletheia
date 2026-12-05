//
//  LibrarySortTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Tagged
import Testing

@testable import Aletheia

@Suite("LibrarySort")
struct LibrarySortTests {

    private func entry(_ id: Int64, title: String = "Title", unread: Int = 0, added: Double = 0)
        -> LibraryViewModel.Entry
    {
        LibraryViewModel.Entry(
            id: SeriesRecord.ID(rawValue: id), title: title, cover: nil, unreadCount: unread,
            status: .reading, publication: nil, classification: nil,
            addedDate: Date(timeIntervalSince1970: added), updatedDate: .distantPast,
            lastReadDate: .distantPast)
    }

    @Test
    func naturalTitles() {
        let entries = [
            entry(1, title: "Chapter 10"), entry(2, title: "chapter 2"),
            entry(3, title: "Chapter 1"),
        ]

        let ascending = LibrarySort.title.sort(entries, ascending: true).map(\.title)
        let descending = LibrarySort.title.sort(entries, ascending: false).map(\.title)

        #expect(ascending == ["Chapter 1", "chapter 2", "Chapter 10"])
        #expect(descending == ["Chapter 10", "chapter 2", "Chapter 1"])
    }

    @Test
    func unread() {
        let entries = [entry(1, unread: 5), entry(2, unread: 0), entry(3, unread: 12)]

        let ascending = LibrarySort.unread.sort(entries, ascending: true).map(\.id.rawValue)
        let descending = LibrarySort.unread.sort(entries, ascending: false).map(\.id.rawValue)

        #expect(ascending == [2, 1, 3])
        #expect(descending == [3, 1, 2])
    }

    @Test
    func added() {
        let entries = [entry(1, added: 200), entry(2, added: 100), entry(3, added: 300)]

        let sorted = LibrarySort.added.sort(entries, ascending: true).map(\.id.rawValue)

        #expect(sorted == [2, 1, 3])
    }

    @Test
    func defaultsAscending() {
        let ascending = LibrarySort.allCases.filter(\.defaultsAscending)

        #expect(ascending == [.title])
    }
}
