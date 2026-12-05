//
//  ScanlatorOrder.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import SwiftUI

struct ScanlatorOrder: View {
    let groups: [Origin]
    let isLoading: Bool
    var onCommit: (Int64, [Int64]) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var working: [Origin]

    private enum Layout {
        static let placeholderOpacity: Double = 0.1
    }

    init(groups: [Origin], isLoading: Bool, onCommit: @escaping (Int64, [Int64]) -> Void) {
        self.groups = groups
        self.isLoading = isLoading
        self.onCommit = onCommit
        _working = State(initialValue: groups)
    }

    private var changed: [Origin] {
        working.filter { group in
            guard let original = groups.first(where: { $0.id == group.id }) else { return false }
            return original.scanlators.map(\.id) != group.scanlators.map(\.id)
        }
    }

    var body: some View {
        NavigationStack {
            Content
                .navigationTitle("Scanlator Priority")
                .navigationSubtitle("Top group wins shared chapters")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { dismiss() }
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            for origin in changed {
                                onCommit(origin.id, origin.scanlators.map(\.id))
                            }
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .disabled(changed.isEmpty)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .animation(.settle, value: phase)
        .onChange(of: groups) { _, latest in
            guard working.isEmpty else { return }
            working = latest
        }
    }
}

// MARK: - Content

extension ScanlatorOrder {
    fileprivate var phase: LoadPhase {
        if !working.isEmpty { .content } else if isLoading { .pending } else { .empty }
    }

    @ViewBuilder
    fileprivate var Content: some View {
        if working.isEmpty, isLoading {
            SheetSkeleton(rows: 6)
                .transition(.opacity)
        } else if working.isEmpty {
            UnavailableView("No Scanlators Yet", systemImage: "person.2.slash") {
                Text("No chapters have been fetched for this series yet.")
            }
            .transition(.opacity)
        } else {
            List {
                ForEach($working) { $group in
                    Section {
                        ForEach(group.scanlators) { scanlator in
                            Row(scanlator)
                        }
                        .onMove { source, destination in
                            group.scanlators.move(fromOffsets: source, toOffset: destination)
                        }
                    } header: {
                        Header(group)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .transition(.opacity)
        }
    }

    fileprivate func Header(_ group: Origin) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Icon(group.icon)

            Text(group.name)

            if let marker = group.marker {
                Text(verbatim: "· \(marker)")
                    .textCase(nil)
            }
        }
    }

    fileprivate func Row(_ scanlator: Scanlator) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(scanlator.name)
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text("^[\(scanlator.chapterCount) chapter](inflect: true)")
                    .font(.caption2)
                    .foregroundStyle(.muted)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    fileprivate func Icon(_ icon: URL?) -> some View {
        SourceIcon(icon, size: dimensions.size.icon20)
    }
}

// MARK: - Model

extension ScanlatorOrder {
    typealias Origin = DetailsComposer.Sources.Group

    typealias Scanlator = DetailsComposer.Sources.Scanlator
}
