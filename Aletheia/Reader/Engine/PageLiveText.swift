//
//  PageLiveText.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import UIKit
import VisionKit

@MainActor
final class PageLiveText: NSObject {
    private static let analyzer = ImageAnalyzer()

    private let imageView: UIImageView
    private var interaction: ImageAnalysisInteraction?
    private var analysis: Task<Void, Never>?
    private lazy var leave = UITapGestureRecognizer(target: self, action: #selector(handleLeave))

    init(imageView: UIImageView) {
        self.imageView = imageView
        super.init()
    }

    func hasInteractiveItem(at point: CGPoint) -> Bool {
        interaction?.hasInteractiveItem(at: point) == true
    }

    func select(on page: ReaderPage, current: @escaping @MainActor () -> ReaderPage?) {
        guard let image = imageView.image else { return }

        analysis?.cancel()
        analysis = Task { [weak self] in
            let configuration = ImageAnalyzer.Configuration([.text])
            guard
                let result = try? await Self.analyzer.analyze(image, configuration: configuration),
                !Task.isCancelled, let self, current() == page
            else { return }

            let interaction = self.interaction ?? ImageAnalysisInteraction()
            interaction.delegate = self
            interaction.preferredInteractionTypes = .textSelection
            interaction.isSupplementaryInterfaceHidden = true
            interaction.analysis = result
            if self.interaction == nil {
                imageView.addInteraction(interaction)
                imageView.addGestureRecognizer(leave)
            }
            self.interaction = interaction
            interaction.selectableItemsHighlighted = true
        }
    }

    func end() {
        analysis?.cancel()
        analysis = nil
        guard let interaction else { return }
        imageView.removeInteraction(interaction)
        imageView.removeGestureRecognizer(leave)
        self.interaction = nil
    }

    @objc private func handleLeave(_ gesture: UITapGestureRecognizer) {
        guard interaction?.hasInteractiveItem(at: gesture.location(in: imageView)) == false else {
            return
        }
        end()
    }
}

extension PageLiveText: ImageAnalysisInteractionDelegate {
    func interaction(
        _ interaction: ImageAnalysisInteraction,
        highlightSelectedItemsDidChange highlightSelectedItems: Bool
    ) {
        guard !highlightSelectedItems, !interaction.hasActiveTextSelection else { return }
        end()
    }

    func textSelectionDidChange(_ interaction: ImageAnalysisInteraction) {
        guard !interaction.selectableItemsHighlighted, !interaction.hasActiveTextSelection else {
            return
        }
        end()
    }
}
