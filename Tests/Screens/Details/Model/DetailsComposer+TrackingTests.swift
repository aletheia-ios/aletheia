//
//  DetailsComposer+TrackingTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("DetailsComposer.Tracking")
struct DetailsComposerTrackingTests {

    private typealias Tracking = DetailsComposer.Tracking

    private func link(_ tracker: Tracker, progress: Int, queued: Bool = false) -> Tracking.Link {
        Tracking.Link(
            id: 1, tracker: tracker, remoteId: 1, remoteTitle: "", status: .reading,
            progress: progress, total: nil, score: nil, scoreFormat: .point100,
            syncedDate: .distantPast, attemptedDate: .distantPast, failureReason: nil,
            queued: queued)
    }

    @Test
    func noLinks() {
        let banner = Tracking.reconcile(links: [], local: 10, syncing: [])

        #expect(banner == nil)
    }

    @Test
    func pull() {
        let links = [link(.anilist, progress: 12), link(.myAnimeList, progress: 15)]

        let banner = Tracking.reconcile(links: links, local: 10, syncing: [])

        #expect(banner == .pull(15))
    }

    @Test
    func pullOutranksPush() {
        let links = [link(.anilist, progress: 15), link(.myAnimeList, progress: 2)]

        let banner = Tracking.reconcile(links: links, local: 10, syncing: [])

        #expect(banner == .pull(15))
    }

    @Test
    func push() {
        let banner = Tracking.reconcile(
            links: [link(.anilist, progress: 7)], local: 10, syncing: [])

        #expect(banner == .push(10))
    }

    @Test
    func oneBehindIsFine() {
        let banner = Tracking.reconcile(
            links: [link(.anilist, progress: 9)], local: 10, syncing: [])

        #expect(banner == nil)
    }

    @Test
    func queuedOrSyncing() {
        let queued = Tracking.reconcile(
            links: [link(.anilist, progress: 2, queued: true)], local: 10, syncing: [])
        let syncing = Tracking.reconcile(
            links: [link(.anilist, progress: 2)], local: 10, syncing: [.anilist])

        #expect(queued == nil)
        #expect(syncing == nil)
    }

    @Test
    func exactAmongMany() {
        let exact = TrackerCandidate(id: 1, title: "Alpha")
        let search = Tracking.Search(results: [exact, TrackerCandidate(id: 2, title: "Beta")])

        let match = Tracking.match(search, against: ["Alpha"])

        #expect(match == .found(exact))
    }

    @Test
    func loneResult() {
        let only = TrackerCandidate(id: 1, title: "Alpha: The Subtitle")

        let match = Tracking.match(Tracking.Search(results: [only]), against: ["Alpha"])

        #expect(match == .found(only))
    }

    @Test
    func loneResultClaimed() {
        let search = Tracking.Search(
            results: [TrackerCandidate(id: 1, title: "Alpha: The Subtitle")], conflicts: [1: "Beta"]
        )

        let match = Tracking.match(search, against: ["Alpha"])

        #expect(match == .unmatched(count: 1))
    }

    @Test
    func loneResultNovel() {
        let novel = TrackerCandidate(id: 1, title: "Alpha: The Subtitle", format: "Light Novel")

        let match = Tracking.match(Tracking.Search(results: [novel]), against: ["Alpha"])

        #expect(match == .unmatched(count: 1))
    }

    @Test
    func noExactAmongMany() {
        let search = Tracking.Search(
            results: [
                TrackerCandidate(id: 1, title: "Beta"), TrackerCandidate(id: 2, title: "Gamma"),
            ])

        let match = Tracking.match(search, against: ["Alpha"])

        #expect(match == .unmatched(count: 2))
    }
}
