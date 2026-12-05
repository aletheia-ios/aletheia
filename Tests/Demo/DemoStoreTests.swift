//
//  DemoStoreTests.swift
//  Tests
//
//  Created by Angelo Carasig on 20/10/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("DemoStore")
final class DemoStoreTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "demo-store-\(UUID())", directoryHint: .isDirectory)

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @Test
    func roundTrip() throws {
        let store = DemoStore(mode: .record, root: root)

        try store.write(Data("page".utf8), "http", key: "GET https://a.test/1")

        #expect(try store.read("http", key: "GET https://a.test/1") == Data("page".utf8))
    }

    @Test
    func miss() {
        let store = DemoStore(mode: .replay, root: root)

        #expect(throws: DemoStore.Miss.self) { try store.read("http", key: "GET https://a.test/2") }
    }

    @Test
    func recorded() throws {
        let store = DemoStore(mode: .record, root: root)
        #expect(store.recordedDate == nil)

        try store.markRecorded(Date(timeIntervalSince1970: 1_700_000_000))

        #expect(store.recordedDate == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test
    func migratesLegacySidecars() throws {
        let manager = FileManager.default
        let folder = root.appending(path: "scripts", directoryHint: .isDirectory)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("answer".utf8).write(to: folder.appending(path: "abc"))
        try Data("request".utf8).write(to: folder.appending(path: "abc.key"))

        DemoStore.migrateLegacySidecars(in: root)

        #expect(
            !manager.fileExists(
                atPath: folder.appending(path: "abc.key").path(percentEncoded: false)))
        #expect(try Data(contentsOf: folder.appending(path: "abc.req")) == Data("request".utf8))
        #expect(try Data(contentsOf: folder.appending(path: "abc")) == Data("answer".utf8))
    }

    @Test
    func canonical() {
        #expect(DemoStore.canonical(#"{"b":1,"a":{"d":2,"c":3}}"#) == #"{"a":{"c":3,"d":2},"b":1}"#)
    }

    @Test
    func notJSON() {
        #expect(DemoStore.canonical("q=hello") == "q=hello")
    }
}
