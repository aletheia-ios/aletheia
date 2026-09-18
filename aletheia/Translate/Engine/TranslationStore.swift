//
//  TranslationStore.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import NaturalLanguage
import SwiftUI

@MainActor
@Observable
final class TranslationStore {
    var mode: TranslationMode = .off

    var drawing = false

    var focused: Droplet.ID?

    struct Wand: Equatable {
        let id: UUID
        let pages: Set<ReaderPage>
    }

    var wand: Wand?
    var wandFailed = false

    private var wands = 0

    var wanding: Bool {
        wands > 0
    }

    func beginWand() {
        wands += 1
    }

    func endWand() {
        wands = max(0, wands - 1)
    }

    var termsSeen = false

    var detectorReady = false

    private(set) var droplets: [ReaderPage: [Droplet]] = [:]

    private var history: [[ReaderPage: [Droplet]]] = []

    var canUndo: Bool {
        !history.isEmpty
    }

    var isEmpty: Bool {
        droplets.values.allSatisfy(\.isEmpty)
    }

    private let network: NetworkConfiguration = NetworkService()

    func translator(for engine: TranslationEngine) -> (any Translator)? {
        switch engine {
        case .apple: nil
        case .google: GoogleTranslator(network: network)
        case .deepl:
            DeepLTranslator(network: network, instance: TranslationConfiguration.instance)
        }
    }

    nonisolated static func isMeaningful(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter {
            CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
        }

        return letters.count >= TranslationConfiguration.Defaults.minimumCharacters
    }

    nonisolated static func language(of text: String) -> Locale.Language? {
        guard let code = NLLanguageRecognizer.dominantLanguage(for: text) else { return nil }
        return Locale.Language(identifier: code.rawValue)
    }

    func droplets(for page: ReaderPage) -> [Droplet] {
        droplets[page] ?? []
    }

    func placed() -> [Placed] {
        droplets
            .sorted { $0.key.index < $1.key.index }
            .flatMap { page, droplets in
                droplets.map { Placed(page: page, droplet: $0) }
            }
    }

    struct Placed: Identifiable {
        let page: ReaderPage
        let droplet: Droplet

        var id: Droplet.ID { droplet.id }
    }

    func remove(_ id: Droplet.ID, from page: ReaderPage) {
        history.append(droplets)
        droplets[page]?.removeAll { $0.id == id }
    }

    private func discard(_ id: Droplet.ID, on page: ReaderPage) {
        droplets[page]?.removeAll { $0.id == id }
    }

    func undo() {
        guard let previous = history.popLast() else { return }
        droplets = previous
    }

    func erase() {
        guard !isEmpty else { return }
        history.append(droplets)
        droplets = [:]
    }

    private(set) var generation = 0

    func clear() {
        droplets = [:]
        history = []
        generation += 1
        wandFailed = false
    }

    @discardableResult
    func commit(_ stroke: [CGPoint], on page: ReaderPage, in size: CGSize) -> Droplet {
        history.append(droplets)
        return absorb(stroke, on: page, in: size)
    }

    func commit(_ strokes: [[CGPoint]], on page: ReaderPage, in size: CGSize) -> [Droplet] {
        guard !strokes.isEmpty else { return [] }

        history.append(droplets)

        let made = strokes.map {
            Droplet(
                strokes: [$0],
                brush: TranslationConfiguration.Defaults.foundBrush,
                origin: .found
            )
        }

        droplets[page] = droplets(for: page) + made

        return made
    }

    private func absorb(_ stroke: [CGPoint], on page: ReaderPage, in size: CGSize) -> Droplet {
        let existing = droplets(for: page)
        let brush = TranslationConfiguration.brush
        let reach = brush * size.width * 2
        let touching = existing.filter { $0.overlaps(stroke, within: reach, in: size) }

        let absorbed = Set(touching.map(\.id))
        let droplet = Droplet(
            strokes: touching.flatMap(\.strokes) + [stroke],
            brush: touching.map(\.brush).reduce(brush, max),
            origin: .drawn
        )

        droplets[page] = existing.filter { !absorbed.contains($0.id) } + [droplet]

        return droplet
    }

    func update(_ id: Droplet.ID, on page: ReaderPage, to phase: Droplet.Phase) {
        guard let index = droplets[page]?.firstIndex(where: { $0.id == id }) else { return }
        droplets[page]?[index].phase = phase
    }

    @discardableResult
    func read(_ droplet: Droplet, on page: ReaderPage, from panel: UIImage,
        failures: AppLog.Failures) async -> String? {
        do {
            let text = try await PanelReader.read(
                panel,
                strokes: droplet.strokes,
                brush: droplet.brush,
                expecting: TranslationConfiguration.expected
            )

            guard Self.isMeaningful(text) else {
                switch droplet.origin {
                case .drawn: update(droplet.id, on: page, to: .blank)
                case .found: discard(droplet.id, on: page)
                }

                return nil
            }

            update(droplet.id, on: page, to: .translating(text))
            return text
        } catch let error as TranslationError {
            failures.record("read failed - \(error)", category: .translate)
            update(droplet.id, on: page, to: .failed(error))
            return nil
        } catch {
            guard !Failure.isCancellation(error) else { return nil }
            failures.record("read failed - \(error)", category: .translate)
            update(droplet.id, on: page, to: .failed(.unreadable))
            return nil
        }
    }

    func pending(on page: ReaderPage) -> [(Droplet.ID, String)] {
        droplets(for: page).compactMap { droplet in
            guard case .translating(let text) = droplet.phase else { return nil }
            return (droplet.id, text)
        }
    }
}
