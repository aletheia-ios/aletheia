//
//  KeychainStoreTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 21/9/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("KeychainStore")
struct KeychainStoreTests {

    private func store() -> KeychainStore {
        KeychainStore(service: "moe.aletheia.tests.\(UUID())")
    }

    @Test
    func emptyStore() {
        #expect(store().accounts().isEmpty)
    }

    @Test
    func listsAccounts() throws {
        let subject = store()
        try subject.save("a", account: "moe.aletheia.toonily")
        try subject.save("b", account: "moe.aletheia.kagane")

        let accounts = subject.accounts()

        #expect(accounts == ["moe.aletheia.kagane", "moe.aletheia.toonily"])

        subject.deleteAll()
    }

    @Test
    func deleteAllClears() throws {
        let subject = store()
        try subject.save("a", account: "one")
        try subject.save("b", account: "two")

        subject.deleteAll()

        #expect(subject.accounts().isEmpty)
        #expect(try subject.load(String.self, account: "one") == nil)
    }

    @Test
    func flushIsScopedToItsService() throws {
        let credentials = store()
        let settings = store()
        try credentials.save("captured", account: "mangafire")
        try settings.save("typed", account: "mangafire")

        credentials.deleteAll()

        #expect(credentials.accounts().isEmpty)
        #expect(settings.accounts() == ["mangafire"])

        settings.deleteAll()
    }
}
