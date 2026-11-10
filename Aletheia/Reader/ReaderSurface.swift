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
        controller.onToggleTranslationMode = { translation.mode = translation.mode.toggled }
        engine.attach(controller)
        return controller
    }

    func updateUIViewController(_ controller: ReaderController, context: Context) {
        controller.translationMode = translation.mode

        guard controller.configuration != engine.configuration else { return }
        controller.update(engine.configuration)
    }
}
