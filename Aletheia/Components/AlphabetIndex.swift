//
//  AlphabetIndex.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/9/2026.
//

import SwiftUI

struct AlphabetIndex: View {
    let letters: [String]
    let onSelect: (String) -> Void

    @State private var active: String?

    private enum Layout {
        static let width: CGFloat = 20
        static let rowHeight: CGFloat = 13
        static let trailing: CGFloat = 2
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(letter)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(active == letter ? Palette.brandText : Palette.muted)
                    .frame(width: Layout.width, height: Layout.rowHeight)
            }
        }
        .padding(.trailing, Layout.trailing)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let index = Int(value.location.y / Layout.rowHeight)
                    guard letters.indices.contains(index) else { return }
                    guard active != letters[index] else { return }

                    active = letters[index]
                    onSelect(letters[index])
                }
                .onEnded { _ in active = nil }
        )
        .sensoryFeedback(.selection, trigger: active)
        .accessibilityHidden(true)
    }
}

extension AlphabetIndex {
    nonisolated static func letter(for title: String) -> String {
        guard let first = title.trimmingCharacters(in: .whitespaces).first,
            let folded = String(first).folding(
                options: [.diacriticInsensitive, .caseInsensitive], locale: .current
            ).uppercased().first,
            folded.isLetter, folded.isASCII
        else { return "#" }

        return String(folded)
    }
}
