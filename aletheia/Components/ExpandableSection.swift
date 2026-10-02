//
//  ExpandableSection.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct ExpandableSection<Content: View>: View {
    @Environment(\.dimensions) private var dimensions

    let title: String
    var count: Int?
    let isExpanded: Bool
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content

    private enum Layout {
        static var foldedRotation: Double { -90 }
    }

    init(
        title: String,
        count: Int? = nil,
        isExpanded: Bool,
        toggle: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.count = count
        self.isExpanded = isExpanded
        self.toggle = toggle
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: dimensions.spacing.space12) {
                Image(systemName: "chevron.down")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 0 : Layout.foldedRotation))
                    .animation(.settle, value: isExpanded)

                Text(title)
                    .font(.headline)

                if let count {
                    Text("\(count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer()
            }
            .padding(.vertical, dimensions.spacing.space8)
            .contentShape(.rect)
            .tappable(action: toggle)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                VStack(spacing: 0) {
                    content()
                }
                .transition(
                    .asymmetric(
                        insertion: .push(from: .top).combined(with: .opacity),
                        removal: .push(from: .bottom).combined(with: .opacity)
                    ))
            }
        }
    }
}
