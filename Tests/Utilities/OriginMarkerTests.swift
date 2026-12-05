//
//  OriginMarkerTests.swift
//  Tests
//
//  Created by Angelo Carasig on 11/10/2026.
//

import Testing

@testable import Aletheia

@Suite("OriginMarker")
struct OriginMarkerTests {

    private func peer(
        _ id: Int, _ name: String, source: String?, series: String, host: String?
    ) -> OriginMarker.Peer<Int> {
        OriginMarker.Peer(
            id: id, name: name, sourceSlug: source, seriesSlug: series, listHost: host)
    }

    @Test
    func uniqueName() {
        let names = ["Atsumaru", "MangaDex"]

        let marker = OriginMarker.make(slug: "y1YN", name: "Atsumaru", among: names)

        #expect(marker == nil)
    }

    @Test
    func sharedName() {
        let names = ["Atsumaru", "Atsumaru", "MangaDex"]

        let first = OriginMarker.make(slug: "y1YN", name: "Atsumaru", among: names)
        let second = OriginMarker.make(slug: "Ockd", name: "Atsumaru", among: names)

        #expect(first == "y1YN")
        #expect(second == "Ockd")
    }

    @Test
    func longSlug() {
        let names = ["MangaDex", "MangaDex"]

        let marker = OriginMarker.make(
            slug: "32d76d19-8a05-4db0-9fc2-e0b0648fe9d0", name: "MangaDex", among: names)

        #expect(marker == "32d76d19...")
    }

    @Test
    func label() {
        let marked = OriginMarker.label("Atsumaru", marker: "y1YN")
        let plain = OriginMarker.label("Atsumaru", marker: nil)

        #expect(marked == "Atsumaru (y1YN)")
        #expect(plain == "Atsumaru")
    }

    @Test
    func markersUniqueNames() {
        let peers = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer(1, "Paris", source: "moe.b", series: "Ockd", host: nil),
        ]

        let markers = OriginMarker.markers(peers)

        #expect(markers == [:])
    }

    @Test
    func markersTwinInstalls() {
        let peers = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: "www.mirror.example"),
            peer(2, "Paris", source: "moe.c", series: "zz", host: nil),
        ]

        let markers = OriginMarker.markers(peers)

        #expect(markers == [0: "lists.example", 1: "mirror.example"])
    }

    @Test
    func markersManualInstall() {
        let listed = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: nil),
        ]
        let long = [
            peer(
                0, "Tokyo", source: "moe.a", series: "y1YN",
                host: "averyveryverylonghost.example"),
            peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: nil),
        ]

        #expect(OriginMarker.markers(listed) == [0: "lists.example", 1: "installed manually"])
        #expect(
            OriginMarker.markers(long) == [0: "averyveryverylonghos...", 1: "installed manually"])
    }

    @Test
    func markersSameHost() {
        let hosted = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: "lists.example"),
        ]
        let unhosted = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: nil),
            peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: nil),
        ]

        #expect(OriginMarker.markers(hosted) == [0: "moe.a", 1: "moe.b"])
        #expect(OriginMarker.markers(unhosted) == [0: "moe.a", 1: "moe.b"])
    }

    @Test
    func markersSameSourceTwice() {
        let series = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer(1, "Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
        ]
        let prefixClash = [
            peer(0, "Tokyo", source: "moe.a", series: "32d76d19-aaaa-1111", host: nil),
            peer(1, "Tokyo", source: "moe.a", series: "32d76d19-bbbb-2222", host: nil),
        ]
        let fullSlug = [
            peer(0, "Tokyo", source: "moe.a", series: "abcdefgh-1-ijklmnop", host: nil),
            peer(1, "Tokyo", source: "moe.a", series: "abcdefgh-2-ijklmnop", host: nil),
        ]
        let mixed = [
            peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer(1, "Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
            peer(2, "Tokyo", source: "moe.b", series: "zz", host: "mirror.example"),
        ]

        #expect(OriginMarker.markers(series) == [0: "y1YN", 1: "Ockd"])
        #expect(OriginMarker.markers(prefixClash) == [0: "...aaa-1111", 1: "...bbb-2222"])
        #expect(
            OriginMarker.markers(fullSlug) == [0: "abcdefgh-1-ijklmnop", 1: "abcdefgh-2-ijklmnop"])
        #expect(
            OriginMarker.markers(mixed)
                == [0: "lists.example · y1YN", 1: "lists.example · Ockd", 2: "mirror.example"])
    }

    @Test
    func markersDisconnectedTwins() {
        let peers = [
            peer(0, "Unavailable Source", source: nil, series: "one-piece", host: nil),
            peer(1, "Unavailable Source", source: nil, series: "one-piece", host: nil),
        ]

        let markers = OriginMarker.markers(peers)

        #expect(markers == [0: "one-piece · 1", 1: "one-piece · 2"])
    }

    @Test
    func markersNeverDuplicate() {
        let lists = [
            [
                peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: "www.mirror.example"),
                peer(2, "Paris", source: "moe.c", series: "zz", host: nil),
            ],
            [
                peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: nil),
            ],
            [
                peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer(1, "Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
            ],
            [
                peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer(1, "Tokyo", source: "moe.b", series: "Ockd", host: "lists.example"),
            ],
            [
                peer(0, "Tokyo", source: "moe.a", series: "32d76d19-aaaa-1111", host: nil),
                peer(1, "Tokyo", source: "moe.a", series: "32d76d19-bbbb-2222", host: nil),
            ],
            [
                peer(0, "Tokyo", source: "moe.a", series: "abcdefgh-1-ijklmnop", host: nil),
                peer(1, "Tokyo", source: "moe.a", series: "abcdefgh-2-ijklmnop", host: nil),
            ],
            [
                peer(0, "Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer(1, "Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
                peer(2, "Tokyo", source: "moe.b", series: "zz", host: "mirror.example"),
            ],
            [
                peer(0, "Tokyo", source: nil, series: "abc", host: nil),
                peer(1, "Tokyo", source: nil, series: "abd", host: nil),
            ],
            [
                peer(0, "Unavailable Source", source: nil, series: "one-piece", host: nil),
                peer(1, "Unavailable Source", source: nil, series: "one-piece", host: nil),
            ],
        ]

        for peers in lists {
            let markers = OriginMarker.markers(peers)

            for name in Set(peers.map(\.name)) {
                let group = peers.filter { $0.name == name }
                guard group.count > 1 else { continue }

                let captions = group.compactMap { markers[$0.id] }

                #expect(captions.count == group.count)
                #expect(Set(captions).count == group.count)
            }
        }
    }
}
