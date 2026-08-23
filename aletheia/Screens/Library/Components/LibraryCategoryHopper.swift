//
//  LibraryCategoryHopper.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import SwiftUI

struct LibraryCategoryHopper: View {
    @Environment(\.dimensions) private var dimensions

    var sections: [LibraryViewModel.Section]
    var activeID: LibraryViewModel.SectionID?
    var onJump: (LibraryViewModel.SectionID) -> Void
    var onTop: () -> Void
    var onCreate: () -> Void

    @State private var showingPicker = false

    private var activeIndex: Int? {
        sections.firstIndex { $0.id == activeID }
    }

    private var previousID: LibraryViewModel.SectionID? {
        guard let activeIndex, activeIndex > 0 else { return nil }
        return sections[activeIndex - 1].id
    }

    private var nextID: LibraryViewModel.SectionID? {
        guard let activeIndex, activeIndex < sections.count - 1 else { return nil }
        return sections[activeIndex + 1].id
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Chevron("chevron.up", enabled: true) {
                if let previousID { onJump(previousID) } else { onTop() }
            }
            CategoryButton
            Chevron("chevron.down", enabled: nextID != nil) {
                if let nextID { onJump(nextID) }
            }
        }
        .glassEffect(.regular.interactive(), in: .capsule)
        .sheet(isPresented: $showingPicker) {
            Picker
        }
    }
}

// MARK: - Buttons

extension LibraryCategoryHopper {
    fileprivate func Chevron(
        _ systemImage: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: dimensions.size.icon20, weight: .medium))
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .foregroundStyle(enabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            .contentShape(.circle)
            .tappable(action: action)
            .disabled(!enabled)
    }

    fileprivate var CategoryButton: some View {
        Image(systemName: "books.vertical")
            .font(.system(size: dimensions.size.icon20, weight: .medium))
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .contentShape(.circle)
            .tappable { showingPicker = true }
            .accessibilityLabel("Jump to Collection")
    }
}

// MARK: - Picker

extension LibraryCategoryHopper {
    fileprivate var Picker: some View {
        NavigationStack {
            List {
                ForEach(sections) { section in
                    Button {
                        onJump(section.id)
                        showingPicker = false
                    } label: {
                        HStack {
                            if section.isLocked {
                                GlitchText(text: section.name)
                                    .foregroundStyle(.primary)

                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(section.name)
                                    .foregroundStyle(.primary)
                            }

                            Spacer()

                            Text("\(section.entries.count)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    showingPicker = false
                    onCreate()
                } label: {
                    Label("New Collection", systemImage: "plus")
                        .foregroundStyle(.brand)
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Jump to Collection")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
