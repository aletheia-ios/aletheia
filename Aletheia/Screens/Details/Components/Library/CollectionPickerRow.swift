//
//  CollectionPickerRow.swift
//  Aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct CollectionPickerRow: View {
    let collection: DetailsComposer.Library.Collection
    let joined: Bool
    var action: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let settle: Animation = .smooth(duration: 0.2)
    }

    init(
        _ collection: DetailsComposer.Library.Collection, joined: Bool, action: @escaping () -> Void
    ) {
        self.collection = collection
        self.joined = joined
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(collection.name)
                        .fontWeight(joined ? .semibold : .regular)
                        .foregroundStyle(.textPrimary)
                        .lineLimit(1)

                    Text("^[\(collection.count) series](inflect: true)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: dimensions.spacing.space8)

                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.brand)
                    .opacity(joined ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(Layout.settle, value: joined)
        .accessibilityAddTraits(joined ? .isSelected : [])
    }
}
