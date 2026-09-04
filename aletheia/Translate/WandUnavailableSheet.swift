//
//  WandUnavailableSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct WandUnavailableSheet: View {
    var onDismiss: () -> Void

    var body: some View {
        TermsSheet(
            title: "Bubble Detector Needed",
            systemImage: "wand.and.sparkles",
            summary:
                "The wand needs the bubble detector, which is a separate download.",
            terms: [
                .init(
                    "Where to get it",
                    "Settings > Translations > Wand. About 38 MB."
                ),
                .init(
                    "Works offline",
                    "Runs on device, pages aren't uploaded."
                ),
                .init(
                    "Drawing still works",
                    "You can still circle bubbles by hand without it."
                ),
            ],
            confirm: "Got It",
            confirmIcon: "checkmark",
            onConfirm: onDismiss
        )
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        WandUnavailableSheet(onDismiss: {})
    }
}
