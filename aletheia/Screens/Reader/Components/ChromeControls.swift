//
//  ChromeControls.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

extension Glass {
    static func chrome(tint: Double) -> Glass {
        .clear.tint(.black.opacity(tint)).interactive()
    }
}

struct ChromeIcon: View {
    let name: String

    @Environment(\.dimensions) private var dimensions

    init(_ name: String) {
        self.name = name
    }

    var body: some View {
        Image(systemName: name)
            .font(.system(size: dimensions.size.icon16, weight: .semibold))
    }
}

struct ChromeCircular: View {
    let name: String
    let tint: Double
    var size: CGFloat?
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    init(_ name: String, tint: Double, size: CGFloat? = nil, action: @escaping () -> Void) {
        self.name = name
        self.tint = tint
        self.size = size
        self.action = action
    }

    var body: some View {
        let side = size ?? dimensions.size.control

        return ChromeIcon(name)
            .frame(width: side, height: side)
            .glassEffect(.chrome(tint: tint), in: .circle)
            .contentShape(.circle)
            .tappable(action: action)
    }
}

struct ChromeAction: View {
    let name: String
    let label: LocalizedStringKey
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    init(_ name: String, label: LocalizedStringKey, action: @escaping () -> Void) {
        self.name = name
        self.label = label
        self.action = action
    }

    var body: some View {
        ChromeIcon(name)
            .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .contentShape(.circle)
            .tappable(action: action)
            .accessibilityLabel(label)
    }
}
