//
//  ReaderSkeleton.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSkeleton: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(ChromeMetrics.placeholderFill))
            .shimmer()
            .ignoresSafeArea()
    }
}
