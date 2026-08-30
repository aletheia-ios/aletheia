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
    var onReorder: ([CollectionRecord.ID]) -> Void = { _ in }
    var onDelete: (LibraryViewModel.Section) -> Void = { _ in }

    @State private var showingPicker = false
    @State private var editing = false
    @State private var deleting: LibraryViewModel.Section?

    private var collections: [LibraryViewModel.Section] {
        sections.filter { $0.collectionId != nil }
    }

    private var pinned: [LibraryViewModel.Section] {
        sections.filter { $0.collectionId == nil }
    }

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

    private var subtitle: Text {
        sections.isEmpty
            ? Text("Group your series to find them faster")
            : Text("Tap one to scroll straight to it")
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
                ForEach(pinned) { section in
                    Row(section)
                }

                ForEach(collections) { section in
                    Row(section)
                }
                .onMove { offsets, destination in
                    var ordered = collections
                    ordered.move(fromOffsets: offsets, toOffset: destination)
                    onReorder(ordered.compactMap(\.collectionId))
                }
                .onDelete { offsets in
                    guard let first = offsets.first else { return }
                    deleting = collections[first]
                }

                if !editing {
                    Button {
                        showingPicker = false
                        onCreate()
                    } label: {
                        Label("New Collection", systemImage: "plus")
                            .foregroundStyle(.brand)
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Collections")
            .navigationSubtitle(subtitle)
            .navigationBarTitleDisplayMode(.inline)
            .environment(\.editMode, .constant(editing ? .active : .inactive))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !collections.isEmpty {
                        Button(editing ? "Done" : "Edit") {
                            withAnimation(.smooth) { editing.toggle() }
                        }
                    }
                }
            }
            .alert(
                "Delete \(deleting?.name ?? "")?",
                isPresented: Binding(
                    get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { section in
                Button("Delete", role: .destructive) {
                    onDelete(section)
                    deleting = nil
                }
                Button("Cancel", role: .cancel) { deleting = nil }
            } message: { section in
                Text(
                    "^[\(section.total) series](inflect: true) in it stay in your library."
                )
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    fileprivate func Row(_ section: LibraryViewModel.Section) -> some View {
        Button {
            guard !editing else { return }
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

                if section.entries.isEmpty {
                    Text("No matches")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(section.entries.count)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
