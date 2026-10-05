//
//  TranslationStoreTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CoreGraphics
import Foundation
import Testing
@testable import aletheia

@MainActor
@Suite("TranslationStore")
struct TranslationStoreTests {

    private static let size = CGSize(width: 100, height: 100)

    private func page(_ index: Int) -> ReaderPage {
        ReaderPage(chapter: 1, index: index, url: Seed.url.appending(path: "\(index)"))
    }

    private func strokes(_ count: Int) -> [[CGPoint]] {
        (0..<count).map { [CGPoint(x: 0.1 * Double($0), y: 0.1), CGPoint(x: 0.1 * Double($0), y: 0.2)] }
    }

    @Test
    func emptyBatch() {
        let store = TranslationStore()

        let made = store.commit([[CGPoint]](), on: page(0), in: Self.size)

        #expect(made.isEmpty)
        #expect(!store.canUndo)
        #expect(store.isEmpty)
    }

    @Test
    func batchKeepsRegionsApart() {
        let store = TranslationStore()
        let target = page(0)

        let made = store.commit(strokes(2), on: target, in: Self.size)

        #expect(made.count == 2)
        #expect(store.droplets(for: target).map(\.id) == made.map(\.id))
        #expect(made.allSatisfy { $0.origin == .found && $0.brush == TranslationConfiguration.Defaults.foundBrush })
        #expect(store.canUndo)
    }

    @Test
    func undoRestoresSnapshot() {
        let store = TranslationStore()
        let target = page(0)
        let first = store.commit(strokes(1), on: target, in: Self.size)
        _ = store.commit(strokes(3), on: target, in: Self.size)

        store.undo()

        #expect(store.droplets(for: target).map(\.id) == first.map(\.id))
    }

    @Test
    func removeIsUndoable() {
        let store = TranslationStore()
        let target = page(0)
        let made = store.commit(strokes(2), on: target, in: Self.size)

        store.remove(made[0].id, from: target)

        #expect(store.droplets(for: target).map(\.id) == [made[1].id])

        store.undo()

        #expect(store.droplets(for: target).map(\.id) == made.map(\.id))
    }

    @Test
    func eraseEmptyIsNoop() {
        let store = TranslationStore()

        store.erase()

        #expect(!store.canUndo)
    }

    @Test
    func eraseIsOneStep() {
        let store = TranslationStore()
        _ = store.commit(strokes(1), on: page(0), in: Self.size)
        _ = store.commit(strokes(1), on: page(1), in: Self.size)

        store.erase()

        #expect(store.isEmpty)

        store.undo()

        #expect(store.placed().count == 2)
    }

    @Test
    func clearResets() {
        let store = TranslationStore()
        _ = store.commit(strokes(2), on: page(0), in: Self.size)
        store.wandFailed = true
        let generation = store.generation

        store.clear()

        #expect(store.isEmpty)
        #expect(!store.canUndo)
        #expect(!store.wandFailed)
        #expect(store.generation == generation + 1)
    }

    @Test
    func placedByPage() {
        let store = TranslationStore()
        let late = store.commit(strokes(1), on: page(3), in: Self.size)
        let early = store.commit(strokes(1), on: page(1), in: Self.size)

        let placed = store.placed()

        #expect(placed.map(\.page.index) == [1, 3])
        #expect(placed.map(\.id) == early.map(\.id) + late.map(\.id))
    }

    @Test
    func pendingIsTranslating() {
        let store = TranslationStore()
        let target = page(0)
        let made = store.commit(strokes(3), on: target, in: Self.size)
        store.update(made[0].id, on: target, to: .translating("hello"))
        store.update(made[1].id, on: target, to: .done("done"))

        let pending = store.pending(on: target)

        #expect(pending.map(\.0) == [made[0].id])
        #expect(pending.map(\.1) == ["hello"])
    }

    @Test
    func updateUnknownIsIgnored() {
        let store = TranslationStore()
        let target = page(0)
        _ = store.commit(strokes(1), on: target, in: Self.size)

        store.update(UUID(), on: target, to: .blank)

        #expect(store.droplets(for: target).map(\.phase) == [.reading])
    }

    @Test
    func wandCounter() {
        let store = TranslationStore()
        store.beginWand()
        store.beginWand()

        store.endWand()

        #expect(store.wanding)

        store.endWand()
        store.endWand()
        store.beginWand()

        #expect(store.wanding)
    }

    @Test(arguments: [("!", false), ("a!", false), ("ab", true), ("1?2", true), ("...", false), ("\u{3053}\u{3093}", true)])
    func meaningful(text: String, expected: Bool) {
        #expect(TranslationStore.isMeaningful(text) == expected)
    }

    @Test
    func detectsJapanese() {
        let language = TranslationStore.language(of: "\u{3053}\u{308C}\u{306F}\u{65E5}\u{672C}\u{8A9E}\u{3067}\u{66F8}\u{304B}\u{308C}\u{305F}\u{6587}\u{7AE0}\u{3067}\u{3059}")

        #expect(language?.languageCode == .japanese)
    }

    @Test
    func appleHasNoTranslator() {
        let store = TranslationStore()

        let translator = store.translator(for: .apple)

        #expect(translator == nil)
    }
}
