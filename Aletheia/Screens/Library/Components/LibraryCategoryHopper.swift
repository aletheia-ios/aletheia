//
//  LibraryCategoryHopper.swift
//  Aletheia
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
    @State private var hops = 0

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
        guard let activeIndex else { return sections.first?.id }
        guard activeIndex < sections.count - 1 else { return nil }
        return sections[activeIndex + 1].id
    }

    private var subtitle: Text {
        if editing {
            Text("Drag to reorder, swipe to delete")
        } else if collections.isEmpty {
            Text("Group your series to find them faster")
        } else {
            Text("^[\(collections.count) collection](inflect: true)")
        }
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space4) {
            Chevron("chevron.up", label: "Previous Collection", enabled: true) {
                if let previousID {
                    onJump(previousID)
                    hops += 1
                } else {
                    onTop()
                }
            }
            CategoryButton
            Chevron("chevron.down", label: "Next Collection", enabled: nextID != nil) {
                guard let nextID else { return }
                onJump(nextID)
                hops += 1
            }
        }
        .glassEffect(.regular.interactive(), in: .capsule)
        .sensoryFeedback(.impact(weight: .light), trigger: hops)
        .sheet(isPresented: $showingPicker) {
            Picker
        }
    }
}

// MARK: - Buttons

extension LibraryCategoryHopper {
    fileprivate func Chevron(
        _ systemImage: String,
        label: LocalizedStringKey,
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
            .accessibilityLabel(label)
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Collection", systemImage: "plus") {
                        showingPicker = false
                        onCreate()
                    }
                    .disabled(editing)
                }
            }
            .deleteCollectionAlert($deleting, onDelete: onDelete)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    fileprivate func Row(_ section: LibraryViewModel.Section) -> some View {
        let active = section.id == activeID

        return Button {
            guard !editing else { return }
            onJump(section.id)
            showingPicker = false
        } label: {
            HStack {
                Circle()
                    .fill(.brand)
                    .frame(width: dimensions.size.dot, height: dimensions.size.dot)
                    .opacity(active ? 1 : 0)

                if section.isLocked {
                    BrailleText(text: section.name)
                        .foregroundStyle(active ? AnyShapeStyle(.brand) : AnyShapeStyle(.primary))

                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(section.name)
                        .foregroundStyle(active ? AnyShapeStyle(.brand) : AnyShapeStyle(.primary))
                }

                Spacer()

                Text("\(section.entries.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

extension View {
    func deleteCollectionAlert(
        _ deleting: Binding<LibraryViewModel.Section?>,
        onDelete: @escaping (LibraryViewModel.Section) -> Void
    ) -> some View {
        alert(
            deleting.wrappedValue?.isLocked == true
                ? Text("Delete Locked Collection?")
                : Text("Delete \(deleting.wrappedValue?.name ?? "")?"),
            isPresented: Binding(
                get: { deleting.wrappedValue != nil },
                set: { if !$0 { deleting.wrappedValue = nil } }),
            presenting: deleting.wrappedValue
        ) { section in
            Button("Delete", role: .destructive) {
                onDelete(section)
                deleting.wrappedValue = nil
            }
            Button("Cancel", role: .cancel) { deleting.wrappedValue = nil }
        } message: { section in
            if section.total == 1 {
                Text("1 series in it stays in your library.")
            } else if section.total > 1 {
                Text("\(section.total) series in it stay in your library.")
            }
        }
    }
}
