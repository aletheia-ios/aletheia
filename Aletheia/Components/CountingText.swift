//
//  CountingText.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct CountingText: View, Animatable {
    var value: Double
    let format: (Double) -> String

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(format(value))
            .monospacedDigit()
            .contentTransition(.numericText())
    }
}
