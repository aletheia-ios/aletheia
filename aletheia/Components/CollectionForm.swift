//
//  CollectionForm.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct CollectionForm: View {
    let isSaving: Bool
    let editing: Draft?
    var onSubmit: (Draft) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?

    @State private var name: String
    @State private var summary: String
    @State private var hideFromHome: Bool
    @State private var requiresFaceId: Bool

    init(isSaving: Bool, editing: Draft? = nil, onSubmit: @escaping (Draft) -> Void) {
        self.isSaving = isSaving
        self.editing = editing
        self.onSubmit = onSubmit
        _name = State(initialValue: editing?.name ?? "")
        _summary = State(initialValue: editing?.description ?? "")
        _hideFromHome = State(initialValue: editing?.hideFromHome ?? false)
        _requiresFaceId = State(initialValue: editing?.requiresFaceId ?? false)
    }

    struct Draft {
        var name: String
        var description: String?
        var hideFromHome: Bool
        var requiresFaceId: Bool
    }

    private enum Field {
        case name
        case summary
    }

    private enum Layout {
        static let nameLimit = 50
        static let summaryLimit = 200
        static let summaryLines = 3...6
        static let warnAt = 10
        static let previewCards = 3
        static let previewCardWidth: CGFloat = 64
        static let untitled = "New Collection"
    }

    private var trimmed: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedSummary: String {
        summary.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isReserved: Bool {
        CollectionRecord.isReserved(trimmed)
    }

    private var hasChanges: Bool {
        guard let editing else { return true }
        return trimmed != editing.name || trimmedSummary != (editing.description ?? "")
    }

    private var canSubmit: Bool {
        !trimmed.isEmpty && !isReserved && !isSaving && hasChanges
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Preview
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    TextField("Name", text: $name)
                        .focused($focused, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focused = .summary }
                        .onChange(of: name) { _, value in
                            name = String(value.prefix(Layout.nameLimit))
                        }
                } header: {
                    Text("Name")
                } footer: {
                    if isReserved {
                        Text("\"\(trimmed)\" is used by the library itself. Pick another name.")
                            .foregroundStyle(Palette.warning)
                    } else {
                        Remaining(name.count, of: Layout.nameLimit)
                    }
                }

                Section {
                    TextField("Optional", text: $summary, axis: .vertical)
                        .lineLimit(Layout.summaryLines)
                        .focused($focused, equals: .summary)
                        .onChange(of: summary) { _, value in
                            summary = String(value.prefix(Layout.summaryLimit))
                        }
                } header: {
                    Text("Description")
                } footer: {
                    Remaining(summary.count, of: Layout.summaryLimit)
                }

                if editing == nil {
                    Section {
                        Banner(
                            "Smart Filters",
                            message: "Turn this on in the collection's settings.",
                            systemImage: "line.3.horizontal.decrease",
                            tone: .neutral
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }


                if editing == nil {
                    Section {
                        Toggle("Hide from Home", isOn: $hideFromHome)
                    } footer: {
                        Text("Series in this collection won't appear anywhere on Home.")
                    }

                    Section {
                        Toggle("Require Face ID", isOn: $requiresFaceId)
                    } footer: {
                        Text("Locked in Library until you unlock it. Unlocking lasts until you quit the app.")
                    }
                }
            }
            .navigationTitle(editing == nil ? "New Collection" : "Edit Collection")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(editing == nil ? "Create" : "Save") {
                        onSubmit(
                            Draft(
                                name: trimmed,
                                description: trimmedSummary.isEmpty ? nil : trimmedSummary,
                                hideFromHome: hideFromHome,
                                requiresFaceId: requiresFaceId
                            )
                        )
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSubmit)
                }
            }
            .task { focused = .name }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private func Remaining(_ used: Int, of limit: Int) -> some View {
        let left = limit - used

        if left <= Layout.warnAt {
            Text("^[\(left) character](inflect: true) left")
                .foregroundStyle(left == 0 ? Palette.warning : Palette.muted)
        }
    }
}

// MARK: - Preview block

extension CollectionForm {
    fileprivate var Preview: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text("Preview")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.tertiary)

            PreviewHeader

            HStack(spacing: dimensions.spacing.space12) {
                ForEach(0..<Layout.previewCards, id: \.self) { _ in
                    LibraryCard()
                        .frame(width: Layout.previewCardWidth)
                }

                Spacer(minLength: 0)
            }
            .shimmer()
        }
        .padding(dimensions.spacing.space16)
        .animation(.smooth, value: requiresFaceId)
    }

    fileprivate var PreviewHeader: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            HStack(spacing: dimensions.spacing.space12) {
                if requiresFaceId {
                    GlitchText(text: trimmed.isEmpty ? Layout.untitled : trimmed)
                        .font(.headline)
                        .foregroundStyle(trimmed.isEmpty ? .tertiary : .primary)
                } else {
                    Text(trimmed.isEmpty ? Layout.untitled : trimmed)
                        .font(.headline)
                        .foregroundStyle(trimmed.isEmpty ? .tertiary : .primary)
                }

                Text("0")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer(minLength: 0)

                if requiresFaceId {
                    Image(systemName: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: dimensions.spacing.space4) {
                        Image(systemName: "arrow.down")
                            .font(.caption)
                            .fontWeight(.semibold)

                        Text(LibrarySort.added.label)
                            .font(.subheadline)
                    }
                    .foregroundStyle(.secondary)

                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)

            if !trimmedSummary.isEmpty {
                Text(trimmedSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

}

#Preview("New collection") {
    Color.clear.sheet(isPresented: .constant(true)) {
        CollectionForm(isSaving: false, onSubmit: { _ in })
    }
}

#Preview("Saving") {
    Color.clear.sheet(isPresented: .constant(true)) {
        CollectionForm(isSaving: true, onSubmit: { _ in })
    }
}

#Preview("Editing") {
    Color.clear.sheet(isPresented: .constant(true)) {
        CollectionForm(
            isSaving: false,
            editing: CollectionForm.Draft(
                name: "Currently Reading",
                description: "Everything I'm partway through",
                hideFromHome: false,
                requiresFaceId: true
            ),
            onSubmit: { _ in }
        )
    }
}
