//
//  ReconnectViewModelTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("ReconnectViewModel")
struct ReconnectViewModelTests {

    private static let home = URL(string: "https://home.test/index.json")!
    private static let other = URL(string: "https://other.test/index.json")!
    private static let third = URL(string: "https://third.test/index.json")!

    private static var missing: LibraryBackup.SourceEntry {
        var entry = LibraryBackup.SourceEntry()
        entry.slug = "moe.old"
        entry.name = "Old"
        entry.listURL = home.absoluteString
        return entry
    }

    private static func entry(
        _ slug: String,
        replaces: [String] = [],
        contract: Int = 1
    ) -> SourceIndex.Entry {
        SourceIndex.Entry(
            slug: slug, name: slug, version: "1.0.0", minAppVersion: "0",
            contractVersion: ContractVersion(major: contract, minor: 0), contentRating: .mixed,
            languages: [.english], size: 0, sha256: "", updatedDate: .now, downloadURL: Seed.url,
            iconURL: Seed.url, replaces: replaces, builtWith: nil)
    }

    private static func list(_ url: URL, _ entries: [SourceIndex.Entry]) -> SourceList {
        SourceList(
            record: SourceListRecord(url: url, name: url.host() ?? ""),
            index: SourceIndex(name: url.host() ?? "", updatedDate: .now, sources: entries))
    }

    @Test
    func leavingOne() {
        let message = ReconnectViewModel.leaving(1)

        #expect(message.hasPrefix("1 source is still disconnected. "))
    }

    @Test
    func leavingMany() {
        let message = ReconnectViewModel.leaving(8)

        #expect(message.hasPrefix("8 sources are still disconnected. "))
    }

    @Test
    func installed() {
        let lists = [Self.list(Self.home, [Self.entry("moe.old")])]

        let state = ReconnectViewModel.resolve(Self.missing, in: lists, installed: { _ in true })

        #expect(state == .installed)
    }

    @Test
    func readyPrefersOwnList() {
        let entry = Self.entry("moe.old")
        let lists = [
            Self.list(Self.other, [entry]), Self.list(Self.third, [entry]),
            Self.list(Self.home, [entry]),
        ]

        let state = ReconnectViewModel.resolve(Self.missing, in: lists, installed: { _ in false })

        #expect(state == .ready(entry, listURL: Self.home))
    }

    @Test
    func readyElsewhere() {
        let entry = Self.entry("moe.old")
        let lists = [Self.list(Self.home, []), Self.list(Self.other, [entry])]

        let state = ReconnectViewModel.resolve(Self.missing, in: lists, installed: { _ in false })

        #expect(state == .ready(entry, listURL: Self.other))
    }

    @Test
    func blocked() {
        let lists = [Self.list(Self.home, [Self.entry("moe.old", contract: 99)])]

        let state = ReconnectViewModel.resolve(Self.missing, in: lists, installed: { _ in false })

        #expect(state == .blocked(.contractUnsupported(ContractVersion(major: 99, minor: 0))))
    }

    @Test
    func renamed() {
        let entry = Self.entry("moe.new", replaces: ["moe.old"])
        let lists = [Self.list(Self.home, [entry])]

        let state = ReconnectViewModel.resolve(Self.missing, in: lists, installed: { _ in false })

        #expect(state == .renamed(entry, listURL: Self.home, from: "moe.old"))
    }

    @Test
    func unmapped() {
        let lists = [Self.list(Self.home, [Self.entry("moe.unrelated")])]

        let state = ReconnectViewModel.resolve(Self.missing, in: lists, installed: { _ in false })

        #expect(state == .unmapped)
    }
}
