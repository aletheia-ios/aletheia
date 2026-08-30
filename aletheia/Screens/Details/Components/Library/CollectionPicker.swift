//
//  CollectionPicker.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct CollectionPicker: View {
    let collections: [CollectionPicker.Item]
    let isSaving: Bool
    var onToggle: (Int64) -> Void
    var onCreate: (CollectionForm.Draft) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var working: Set<Int64>
    @State private var touched = false
    @State private var showingCreate = false

    init(
        collections: [CollectionPicker.Item],
        isSaving: Bool,
        onToggle: @escaping (Int64) -> Void,
        onCreate: @escaping (CollectionForm.Draft) -> Void
    ) {
        self.collections = collections
        self.isSaving = isSaving
        self.onToggle = onToggle
        self.onCreate = onCreate
        _working = State(initialValue: Set(collections.filter(\.contains).map(\.id)))
    }

    private enum Layout {
        static let savingOpacity: Double = 0.6
        static let settle: Animation = .smooth(duration: 0.2)
    }

    private var changed: [Int64] {
        collections.filter { working.contains($0.id) != $0.contains }.map(\.id)
    }

    var body: some View {
        NavigationStack {
            Content
                .navigationTitle("Collections")
                .navigationSubtitle("^[\(working.count) collection](inflect: true) joined")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { dismiss() }
                            .disabled(isSaving)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            changed.forEach(onToggle)
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .disabled(changed.isEmpty || isSaving)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .sheet(isPresented: $showingCreate) {
            CollectionForm(isSaving: isSaving, onCreate: onCreate)
        }
        .sensoryFeedback(.selection, trigger: working)
        .onChange(of: collections) { previous, latest in
            if touched {
                let known = Set(previous.map(\.id))
                working.formUnion(latest.filter { !known.contains($0.id) && $0.contains }.map(\.id))
            } else {
                working = Set(latest.filter(\.contains).map(\.id))
            }
        }
    }

    @ViewBuilder
    private var Content: some View {
        if collections.isEmpty {
            EmptyState
        } else {
            List {
                Section {
                    ForEach(collections) { collection in
                        Row(collection)
                    }
                }

                Section {
                    Button {
                        showingCreate = true
                    } label: {
                        Label("New Collection", systemImage: "plus")
                            .foregroundStyle(.brand)
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollContentBackground(.hidden)
            .opacity(isSaving ? Layout.savingOpacity : 1)
            .animation(Layout.settle, value: working)
        }
    }

    private func Row(_ collection: CollectionPicker.Item) -> some View {
        CollectionPickerRow(collection, joined: working.contains(collection.id)) {
            touched = true
            if working.contains(collection.id) {
                working.remove(collection.id)
            } else {
                working.insert(collection.id)
            }
        }
    }

    private var EmptyState: some View {
        ContentUnavailableView {
            Label("No Collections", systemImage: "rectangle.stack")
        } description: {
            Text("Create a collection to organise your library")
        } actions: {
            Button("Create Collection") { showingCreate = true }
                .buttonStyle(.glassProminent)
        }
    }
}

extension CollectionPicker {
    typealias Item = DetailsComposer.Library.Collection
}

struct CollectionPickerRow: View {
    let collection: CollectionPicker.Item
    let joined: Bool
    var action: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let settle: Animation = .smooth(duration: 0.2)
    }

    init(_ collection: CollectionPicker.Item, joined: Bool, action: @escaping () -> Void) {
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

// MARK: - Previews

private enum Sample {
    static let many: [CollectionPicker.Item] = [
        .init(id: 1, name: "Currently Reading", count: 12, contains: true),
        .init(id: 2, name: "Isekai", count: 48, contains: false),
        .init(id: 3, name: "Finished", count: 106, contains: false),
        .init(id: 4, name: "On Hold", count: 3, contains: true),
        .init(id: 5, name: "Recommended by Ren", count: 1, contains: false),
    ]
}

#Preview("Collections") {
    Color.clear.sheet(isPresented: .constant(true)) {
        CollectionPicker(
            collections: Sample.many,
            isSaving: false,
            onToggle: { _ in },
            onCreate: { _ in }
        )
    }
}

#Preview("None joined") {
    Color.clear.sheet(isPresented: .constant(true)) {
        CollectionPicker(
            collections: Sample.many.map {
                .init(id: $0.id, name: $0.name, count: $0.count, contains: false)
            },
            isSaving: false,
            onToggle: { _ in },
            onCreate: { _ in }
        )
    }
}

#Preview("Empty") {
    Color.clear.sheet(isPresented: .constant(true)) {
        CollectionPicker(
            collections: [],
            isSaving: false,
            onToggle: { _ in },
            onCreate: { _ in }
        )
    }
}
