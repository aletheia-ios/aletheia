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
                "Draw over a speech bubble and it comes back in English. Three things worth knowing.",
            terms: [
                .init(
                    "The page stops scrolling",
                    "While translating is on, dragging draws instead of turning the page. Turn it off to read on."
                ),
                .init(
                    "It won't always be right",
                    "Nothing checks the translation afterwards, and a bubble read wrongly still comes back reading fluently."
                ),
                .init(
                    "Marks don't stick around",
                    "What you draw lasts until you change chapter or close the reader. Nothing is saved."
                ),
            ],
            confirm: "Start Translating",
            confirmIcon: "translate",
            footnote:
                "Languages are downloaded in the Settings app, under Apps › Translate › Languages.",
            onConfirm: onContinue
        )
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        TranslationTermsSheet(onContinue: {})
    }
}
