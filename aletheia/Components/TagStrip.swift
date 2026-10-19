//
//  TagStrip.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import SwiftUI

struct TagStrip: View {
    let tags: [String]
    let limit: Int

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        if !tags.isEmpty {
            ViewThatFits(in: .horizontal) {
                ForEach((1...min(tags.count, limit)).reversed(), id: \.self) { shown in
                    HStack(spacing: dimensions.spacing.space4) {
                        ForEach(tags.prefix(shown), id: \.self) { tag in
                            Badge(text: tag, tone: .neutral, size: .compact)
                                .lineLimit(1)
                        }
                        if tags.count > shown {
                            Text(verbatim: "+\(tags.count - shown)")
                                .font(.caption2)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
