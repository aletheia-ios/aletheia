//
//  ReaderSurface.swift
//  aletheia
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
        engine.attach(controller)
        return controller
    }

    func updateUIViewController(_ controller: ReaderController, context: Context) {
        controller.isPainting = translation.painting

        guard controller.configuration != engine.configuration else { return }
        controller.update(engine.configuration)
    }
}
