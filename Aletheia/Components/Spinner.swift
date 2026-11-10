//
//  Spinner.swift
//  Aletheia
//
//  Created by Angelo Carasig on 14/10/2026.
//

import SwiftUI

struct Spinner: View {
    var tint: Color = .muted

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "progress.indicator")
            .foregroundStyle(tint)
            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
            .accessibilityLabel("Loading")
    }
}
