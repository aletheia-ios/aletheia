//
//  TranslationStoreTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import Aletheia

@MainActor
@Suite("TranslationStore")
struct TranslationStoreTests {

    private static let size = CGSize(width: 100, height: 100)

    private func page(_ index: Int) -> ReaderPage {
        ReaderPage(chapter: 1, index: index, url: Seed.url.appending(path: "\(index)"))
    }

    private func strokes(_ count: Int) -> [[CGPoint]] {
        (0..<count).map {
            [CGPoint(x: 0.1 * Double($0), y: 0.1), CGPoint(x: 0.1 * Double($0), y: 0.2)]
        }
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
        #expect(
            made.allSatisfy {
                $0.origin == .found && $0.brush == TranslationConfiguration.Defaults.foundBrush
            })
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
    func findTextHoldsBack() {
        let store = TranslationStore()

        let made = store.commit(strokes(2), on: page(0), in: Self.size, translates: false)

        #expect(made.allSatisfy { $0.origin == .found && !$0.translates })
    }

    @Test
    func claimOncePerPage() {
        let store = TranslationStore()
        let wand = TranslationStore.Wand(id: UUID(), pages: [page(0), page(1)])

        let first = store.claim(wand, for: page(0))
        let again = store.claim(wand, for: page(0))
        let other = store.claim(wand, for: page(1))
        let outside = store.claim(wand, for: page(2))

        #expect(first)
        #expect(!again)
        #expect(other)
        #expect(!outside)
    }

    @Test
    func clearForgetsClaims() {
        let store = TranslationStore()
        let wand = TranslationStore.Wand(id: UUID(), pages: [page(0)])
        _ = store.claim(wand, for: page(0))

        store.clear()

        #expect(store.claim(wand, for: page(0)))
    }

    @Test
    func translateRead() throws {
        let store = TranslationStore()
        let target = page(0)
        let made = try #require(
            store.commit(strokes(1), on: target, in: Self.size, translates: false).first)
        store.setLines(["JUST", "NOW..."], for: made.id, on: target)
        store.update(made.id, on: target, to: .read)

        let text = store.translate(made.id, on: target)

        let droplet = try #require(store.droplets(for: target).first)
        #expect(text == "JUST NOW...")
        #expect(droplet.phase == .translating("JUST NOW..."))
        #expect(droplet.translates)
        #expect(store.pending(on: target).map(\.1) == ["JUST NOW..."])
    }

    @Test(arguments: [false, true])
    func readStopsForFindText(translates: Bool) async throws {
        let store = TranslationStore()
        let target = page(0)
        let panel = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 200)).image {
            context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 600, height: 200))
            ("HELLO THERE" as NSString).draw(
                at: CGPoint(x: 60, y: 60),
                withAttributes: [
                    .font: UIFont.boldSystemFont(ofSize: 64), .foregroundColor: UIColor.black,
                ])
        }
        let whole = [
            [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)]
        ]
        let droplet = try #require(
            store.commit(
                whole, on: target, in: CGSize(width: 600, height: 200), translates: translates
            ).first)

        let text = await store.read(droplet, on: target, from: panel, failures: AppLog.Failures())

        let read = try #require(store.droplets(for: target).first)
        #expect(text?.uppercased().contains("HELLO") == true)
        #expect(read.lines.isEmpty == false)
        #expect(read.phase == (translates ? .translating(text ?? "") : .read))
    }

    @Test
    func translateUnread() throws {
        let store = TranslationStore()
        let target = page(0)
        let made = try #require(
            store.commit(strokes(1), on: target, in: Self.size, translates: false).first)

        let text = store.translate(made.id, on: target)

        #expect(text == nil)
        #expect(store.droplets(for: target).first?.phase == .reading)
    }

    @Test
    func clearPage() {
        let store = TranslationStore()
        _ = store.commit(strokes(2), on: page(0), in: Self.size, translates: false)
        _ = store.commit(strokes(1), on: page(1), in: Self.size)

        store.remove(from: page(0))

        #expect(store.droplets(for: page(0)).isEmpty)
        #expect(store.droplets(for: page(1)).count == 1)

        store.undo()

        #expect(store.droplets(for: page(0)).count == 2)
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

    @Test(arguments: [
        ("!", false), ("a!", false), ("ab", true), ("1?2", true), ("...", false),
        ("\u{3053}\u{3093}", true),
    ])
    func meaningful(text: String, expected: Bool) {
        #expect(TranslationStore.isMeaningful(text) == expected)
    }

    @Test
    func detectsJapanese() {
        let language = TranslationStore.language(
            of:
                "\u{3053}\u{308C}\u{306F}\u{65E5}\u{672C}\u{8A9E}\u{3067}\u{66F8}\u{304B}\u{308C}\u{305F}\u{6587}\u{7AE0}\u{3067}\u{3059}"
        )

        #expect(language?.languageCode == .japanese)
    }

    @Test
    func appleHasNoTranslator() {
        let store = TranslationStore()

        let translator = store.translator(for: .apple)

        #expect(translator == nil)
    }
}
