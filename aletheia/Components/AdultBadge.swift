//
//  AdultBadge.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct AdultBadge: View {
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let size: CGFloat = 9
        static let verticalPadding: CGFloat = 1
    }

    var body: some View {
        Text("18+")
            .font(.system(size: Layout.size, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, dimensions.spacing.space4)
            .padding(.vertical, Layout.verticalPadding)
            .background(.danger, in: .capsule)
    }
}
