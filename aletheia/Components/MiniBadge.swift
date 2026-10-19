//
//  MiniBadge.swift
//  aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct MiniBadge: View {
    let text: Text
    let fill: Color

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let size: CGFloat = 9
        static let verticalPadding: CGFloat = 1
    }

    var body: some View {
        text
            .font(.system(size: Layout.size, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, dimensions.spacing.space4)
            .padding(.vertical, Layout.verticalPadding)
            .background(fill, in: .capsule)
    }
}
