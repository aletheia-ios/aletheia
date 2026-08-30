//
//  LibrarySortSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import SwiftUI

struct LibrarySortSheet: View {
    let section: LibraryViewModel.Section
    var onCommit: (LibrarySort, Bool) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var sort: LibrarySort
    @State private var ascending: Bool

    init(
        section: LibraryViewModel.Section,
        onCommit: @escaping (LibrarySort, Bool) -> Void
    ) {
        self.section = section
        self.onCommit = onCommit
        _sort = State(initialValue: section.sort)
        _ascending = State(initialValue: section.ascending)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Sort By") {
                    ForEach(LibrarySort.allCases) { option in
                        Row(option)
                    }
                }

                Section("Order") {
                    HStack(spacing: dimensions.spacing.space8) {
                        Segment(sort.defaultsAscending)
                        Segment(!sort.defaultsAscending)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(section.name)
            .navigationSubtitle(sort.direction(ascending: ascending))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .animation(.smooth, value: sort)
        .animation(.smooth, value: ascending)
    }

    private func commit() {
        onCommit(sort, ascending)
    }

    private func Segment(_ value: Bool) -> some View {
        let isSelected = ascending == value

        return Text(sort.direction(ascending: value))
            .font(.subheadline)
            .fontWeight(isSelected ? .semibold : .medium)
            .lineLimit(1)
            .contentTransition(.opacity)
            .frame(maxWidth: .infinity)
            .frame(height: dimensions.touchTarget)
            .background(
                isSelected
                    ? AnyShapeStyle(Palette.brand.opacity(0.16))
                    : AnyShapeStyle(.primary.opacity(0.06)),
                in: .capsule
            )
            .foregroundStyle(isSelected ? AnyShapeStyle(.brand) : AnyShapeStyle(.primary))
            .contentShape(.capsule)
            .tappable {
                guard !isSelected else { return }
                withAnimation(.smooth) { ascending = value }
                commit()
            }
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func Row(_ option: LibrarySort) -> some View {
        let isSelected = sort == option

        return HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: option.icon)
                .frame(width: dimensions.size.icon24)
                .foregroundStyle(isSelected ? AnyShapeStyle(.brand) : AnyShapeStyle(.secondary))

            Text(option.label)

            Spacer(minLength: 0)

            Image(systemName: "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.brand)
                .opacity(isSelected ? 1 : 0)
        }
        .contentShape(.rect)
        .tappable {
            guard !isSelected else { return }

            withAnimation(.smooth) {
                sort = option
                ascending = option.defaultsAscending
            }
            commit()
        }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
