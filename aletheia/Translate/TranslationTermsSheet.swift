//
//  TranslationTermsSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct TranslationTermsSheet: View {
    var onContinue: () -> Void

    var body: some View {
        TermsSheet(
            title: "Before You Translate",
            systemImage: "translate",
            summary:
                "Draw around a speech bubble to see it in English. Three things to know before you begin.",
            terms: [
                .init(
                    "Double tap to turn pages",
                    "Dragging draws instead of turning the page. Double tap to switch between drawing and reading without leaving translation."
                ),
                .init(
                    "Translations can be wrong",
                    "Nothing checks the translation. A misread bubble can still come out sounding fine."
                ),
                .init(
                    "Nothing is saved",
                    "Translations disappear when you change chapter or close the reader."
                ),
            ],
            confirm: "Start Translating",
            confirmIcon: "translate",
            footnote:
                "If a language isn't available, add it in the Settings app, under Apps > Translate > Languages.",
            onConfirm: onContinue
        )
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        TranslationTermsSheet(onContinue: {})
    }
}
