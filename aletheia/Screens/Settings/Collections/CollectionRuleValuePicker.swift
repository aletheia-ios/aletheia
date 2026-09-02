//
//  CollectionRuleValuePicker.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

struct RuleValuePicker: View {
    let title: String
    let options: [CollectionSettingsViewModel.Option]
    @Binding var selection: String

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""

    private enum Layout {
        static let cap = 60
    }

    var body: some View {
        NavigationStack {
            List {
                if visible.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(visible) { option in
                            Row(option)
                        }
                    } footer: {
                        if hidden > 0 {
                            Text("^[\(hidden) more](inflect: true). Keep typing to narrow it down.")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .top) {
                Searchbar(searchText: $query, placeholder: "Search \(options.count) \(title.lowercased())")
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.bottom, dimensions.spacing.space8)
                    .background(.bar)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func Row(_ option: CollectionSettingsViewModel.Option) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(option.label)
                .foregroundStyle(.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)

            if option.value == selection {
                Image(systemName: "checkmark")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.brandText)
            }
        }
        .frame(minHeight: dimensions.touchTarget)
        .contentShape(.rect)
        .tappable {
            selection = option.value
            dismiss()
        }
        .listRowBackground(
            option.value == selection
                ? Palette.Tone.brand.subtle
                : Color(.secondarySystemGroupedBackground)
        )
        .accessibilityAddTraits(option.value == selection ? .isSelected : [])
    }

    private var matching: [CollectionSettingsViewModel.Option] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return options }

        return options.filter { $0.label.localizedCaseInsensitiveContains(trimmed) }
    }

    private var visible: [CollectionSettingsViewModel.Option] {
        let matching = matching
        guard matching.count > Layout.cap else { return matching }

        let capped = Array(matching.prefix(Layout.cap))
        guard !capped.contains(where: { $0.value == selection }),
            let chosen = matching.first(where: { $0.value == selection })
        else { return capped }

        return [chosen] + capped
    }

    private var hidden: Int {
        max(0, matching.count - visible.count)
    }
}
