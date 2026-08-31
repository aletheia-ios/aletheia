//
//  BackupTermsSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct BackupTermsSheet: View {
    var onContinue: () -> Void

    var body: some View {
        TermsSheet(
            title: "Before You Export",
            systemImage: "shippingbox",
            summary:
                "A backup carries your library, not the files behind it. Three things worth knowing.",
            terms: [
                .init(
                    "Images stay here",
                    "Covers and downloaded chapters aren't in the file. A restore fetches them again from your sources."
                ),
                .init(
                    "History follows your library",
                    "Reading history is saved per series, so anything you've removed from your library isn't included."
                ),
                .init(
                    "Restoring replaces everything",
                    "Restoring this file replaces the library on that device. It doesn't merge."
                ),
            ],
            confirm: "Export Library",
            confirmIcon: "square.and.arrow.up.on.square",
            onConfirm: onContinue
        )
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        BackupTermsSheet(onContinue: {})
    }
}
