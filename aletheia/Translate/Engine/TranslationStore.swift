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
    var painting = false

    private(set) var droplets: [ReaderPage: [Droplet]] = [:]

    nonisolated static func language(of text: String) -> Locale.Language? {
        guard let code = NLLanguageRecognizer.dominantLanguage(for: text) else { return nil }
        return Locale.Language(identifier: code.rawValue)
    }

    func droplets(for page: ReaderPage) -> [Droplet] {
        droplets[page] ?? []
    }

    func remove(_ id: Droplet.ID, from page: ReaderPage) {
        droplets[page]?.removeAll { $0.id == id }
    }

    func clear() {
        droplets = [:]
    }

    @discardableResult
    func commit(_ stroke: [CGPoint], on page: ReaderPage, in size: CGSize) -> Droplet {
        let existing = droplets(for: page)
        let reach = TranslationConfiguration.brush * size.width * 2
        let touching = existing.filter {
            $0.overlaps(
                stroke, within: reach, brush: TranslationConfiguration.brush, in: size)
        }

        let absorbed = Set(touching.map(\.id))
        let droplet = Droplet(strokes: touching.flatMap(\.strokes) + [stroke])

        droplets[page] = existing.filter { !absorbed.contains($0.id) } + [droplet]

        return droplet
    }

    func update(_ id: Droplet.ID, on page: ReaderPage, to phase: Droplet.Phase) {
        guard let index = droplets[page]?.firstIndex(where: { $0.id == id }) else { return }
        droplets[page]?[index].phase = phase
    }

    @discardableResult
    func read(_ droplet: Droplet, on page: ReaderPage, from panel: UIImage) async -> String? {
        do {
            let text = try await PanelReader.read(
                panel, strokes: droplet.strokes, brush: TranslationConfiguration.brush)

            guard !text.isEmpty else {
                update(droplet.id, on: page, to: .blank)
                return nil
            }

            update(droplet.id, on: page, to: .translating(text))
            return text
        } catch let error as TranslationError {
            update(droplet.id, on: page, to: .failed(error))
            return nil
        } catch {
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
