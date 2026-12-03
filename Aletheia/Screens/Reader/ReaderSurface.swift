//
//  ReaderSurface.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSurface: UIViewControllerRepresentable {
    let engine: ReaderEngine
    let translation: TranslationStore

    func makeUIViewController(context: Context) -> ReaderController {
        let controller = ReaderController(configuration: engine.configuration)
        controller.translation = translation
        controller.separatorContent = Self.separator
        engine.attach(controller)
        return controller
    }

    func updateUIViewController(_ controller: ReaderController, context: Context) {
        controller.translationMode = translation.mode
    }

    static func dismantleUIViewController(_ controller: ReaderController, coordinator: ()) {
        controller.stopLoading()
    }

    @MainActor
    private static func separator(
        _ model: ReaderSeparatorModel, actions: SeparatorCell.Actions
    ) -> any UIContentConfiguration {
        UIHostingConfiguration {
            ReaderSeparatorView(
                model: model,
                onRetry: actions.retry,
                onRetryTracker: actions.retryTracker,
                onComplete: actions.complete,
                onExplainGap: actions.explainGap
            )
        }
        .margins(.all, 0)
    }
}
