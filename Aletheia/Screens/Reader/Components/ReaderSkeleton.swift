//
//  ReaderSkeleton.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSkeleton: View {
    private enum Layout {
        static let fill: Double = 0.12
    }

    var body: some View {
        Rectangle()
            .fill(.white.opacity(Layout.fill))
            .shimmer()
            .ignoresSafeArea()
    }
}
