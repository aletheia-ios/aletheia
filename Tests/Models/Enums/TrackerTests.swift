//
//  TrackerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("Tracker")
struct TrackerTests {

    @Test(arguments: [
        (Tracker.anilist, "https://anilist.co/manga/42"),
        (.myAnimeList, "https://myanimelist.net/manga/42"),
        (.mangaBaka, "https://mangabaka.org/42"),
    ])
    func url(tracker: Tracker, expected: String) {
        #expect(tracker.url(for: 42)?.absoluteString == expected)
    }

    @Test
    func roundTrip() throws {
        for tracker in Tracker.allCases {
            let url = try #require(tracker.url(for: 101_177))

            let id = tracker.remoteId(in: url.absoluteString)

            #expect(id == 101_177)
        }
    }

    @Test
    func slugBesideId() {
        #expect(
            Tracker.anilist.remoteId(
                in: "  https://anilist.co/manga/101177/86-eighty-six?x=1#top \n")
                == 101_177)
    }

    @Test(arguments: [
        "86", "1984", "https://example.com/manga/5", "https://myanimelist.net/manga/5",
    ])
    func notAnAnilistUrl(text: String) {
        #expect(Tracker.anilist.remoteId(in: text) == nil)
    }

    @Test
    func anyTracker() throws {
        let match = try #require(Tracker.remoteId(in: "https://mangabaka.org/555"))

        #expect(match.tracker == .mangaBaka)
        #expect(match.id == 555)
    }

    @Test
    func bareNumber() {
        #expect(Tracker.remoteId(in: "20") == nil)
    }

    @Test
    func policies() {
        #expect(Tracker.anilist.fixedScoreFormat == nil)
        #expect(Tracker.myAnimeList.fixedScoreFormat == .point10)
        #expect(Tracker.mangaBaka.fixedScoreFormat == nil)

        #expect(Tracker.allCases.filter(\.usesPastedToken) == [.mangaBaka])

        #expect(Tracker.allCases.filter { !$0.storesProse } == [.myAnimeList])
    }

    @Test
    func rawValues() {
        #expect(Tracker.allCases.map(\.rawValue) == ["anilist", "myanimelist", "mangabaka"])
        #expect(Tracker.anilist.mark == "AniListMark")
    }
}
