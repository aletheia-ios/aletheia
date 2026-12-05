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

    private func peer(_ name: String, source: String?, series: String, host: String?) -> OriginMarker.Peer {
        OriginMarker.Peer(name: name, sourceSlug: source, seriesSlug: series, listHost: host)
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
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer("Paris", source: "moe.b", series: "Ockd", host: nil),
        ]

        let markers = OriginMarker.markers(peers)

        #expect(markers == [nil, nil])
    }

    @Test
    func markersTwinInstalls() {
        let peers = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer("Tokyo", source: "moe.b", series: "Ockd", host: "www.mirror.example"),
            peer("Paris", source: "moe.c", series: "zz", host: nil),
        ]

        let markers = OriginMarker.markers(peers)

        #expect(markers == ["lists.example", "mirror.example", nil])
    }

    @Test
    func markersManualInstall() {
        let listed = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer("Tokyo", source: "moe.b", series: "Ockd", host: nil),
        ]
        let long = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "averyveryverylonghost.example"),
            peer("Tokyo", source: "moe.b", series: "Ockd", host: nil),
        ]

        #expect(OriginMarker.markers(listed) == ["lists.example", "installed manually"])
        #expect(OriginMarker.markers(long) == ["averyveryverylonghos…", "installed manually"])
    }

    @Test
    func markersSameHost() {
        let hosted = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer("Tokyo", source: "moe.b", series: "Ockd", host: "lists.example"),
        ]
        let unhosted = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: nil),
            peer("Tokyo", source: "moe.b", series: "Ockd", host: nil),
        ]

        #expect(OriginMarker.markers(hosted) == ["moe.a", "moe.b"])
        #expect(OriginMarker.markers(unhosted) == ["moe.a", "moe.b"])
    }

    @Test
    func markersSameSourceTwice() {
        let series = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer("Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
        ]
        let prefixClash = [
            peer("Tokyo", source: "moe.a", series: "32d76d19-aaaa-1111", host: nil),
            peer("Tokyo", source: "moe.a", series: "32d76d19-bbbb-2222", host: nil),
        ]
        let fullSlug = [
            peer("Tokyo", source: "moe.a", series: "abcdefgh-1-ijklmnop", host: nil),
            peer("Tokyo", source: "moe.a", series: "abcdefgh-2-ijklmnop", host: nil),
        ]
        let mixed = [
            peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
            peer("Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
            peer("Tokyo", source: "moe.b", series: "zz", host: "mirror.example"),
        ]

        #expect(OriginMarker.markers(series) == ["y1YN", "Ockd"])
        #expect(OriginMarker.markers(prefixClash) == ["…aaa-1111", "…bbb-2222"])
        #expect(OriginMarker.markers(fullSlug) == ["abcdefgh-1-ijklmnop", "abcdefgh-2-ijklmnop"])
        #expect(OriginMarker.markers(mixed) == ["lists.example · y1YN", "lists.example · Ockd", "mirror.example"])
    }

    @Test
    func markersNeverDuplicate() {
        let lists = [
            [
                peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer("Tokyo", source: "moe.b", series: "Ockd", host: "www.mirror.example"),
                peer("Paris", source: "moe.c", series: "zz", host: nil),
            ],
            [
                peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer("Tokyo", source: "moe.b", series: "Ockd", host: nil),
            ],
            [
                peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer("Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
            ],
            [
                peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer("Tokyo", source: "moe.b", series: "Ockd", host: "lists.example"),
            ],
            [
                peer("Tokyo", source: "moe.a", series: "32d76d19-aaaa-1111", host: nil),
                peer("Tokyo", source: "moe.a", series: "32d76d19-bbbb-2222", host: nil),
            ],
            [
                peer("Tokyo", source: "moe.a", series: "abcdefgh-1-ijklmnop", host: nil),
                peer("Tokyo", source: "moe.a", series: "abcdefgh-2-ijklmnop", host: nil),
            ],
            [
                peer("Tokyo", source: "moe.a", series: "y1YN", host: "lists.example"),
                peer("Tokyo", source: "moe.a", series: "Ockd", host: "lists.example"),
                peer("Tokyo", source: "moe.b", series: "zz", host: "mirror.example"),
            ],
            [
                peer("Tokyo", source: nil, series: "abc", host: nil),
                peer("Tokyo", source: nil, series: "abd", host: nil),
            ],
        ]

        for peers in lists {
            let markers = OriginMarker.markers(peers)

            for name in Set(peers.map(\.name)) {
                let indices = peers.indices.filter { peers[$0].name == name }
                guard indices.count > 1 else { continue }

                let captions = indices.compactMap { markers[$0] }

                #expect(captions.count == indices.count)
                #expect(Set(captions).count == indices.count)
            }
        }
    }
}
