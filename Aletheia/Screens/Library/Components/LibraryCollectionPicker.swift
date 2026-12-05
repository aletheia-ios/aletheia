//
//  LibraryCollectionPicker.swift
//  Aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import SwiftUI

struct LibraryCollectionPicker: View {
    @Environment(\.dismiss) private var dismiss

    let mode: Mode
    let selected: Int
    let targets: [LibraryViewModel.Target]
    var onPick: (LibraryViewModel.Target) -> Void

    enum Mode: Identifiable {
        case add
        case remove

        var id: Self { self }
    }

    private var shown: [LibraryViewModel.Target] {
        mode == .add ? targets : targets.filter { $0.holding > 0 && !$0.isSmart }
    }

    private var hidesSmart: Bool {
        mode == .remove && targets.contains { $0.holding > 0 && $0.isSmart }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(shown) { target in
                        Row(target)
                    }
                } footer: {
                    if hidesSmart {
                        Text(
                            "Smart collections aren't listed. Their active filters would add these series back."
                        )
                    }
                }
            }
            .overlay {
                if shown.isEmpty && !hidesSmart {
                    Empty
                }
            }
            .navigationTitle(mode == .add ? "Add to Collection" : "Remove from Collection")
            .navigationSubtitle("^[\(selected) series](inflect: true) selected")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func Row(_ target: LibraryViewModel.Target) -> some View {
        let done = mode == .add && target.holding == selected

        return Button {
            onPick(target)
            dismiss()
        } label: {
            VStack(alignment: .leading) {
                Text(target.name)
                caption(target)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.primary)
        .disabled(done)
    }

    private func caption(_ target: LibraryViewModel.Target) -> Text {
        let outside = selected - target.holding
        switch mode {
        case .add:
            if target.holding == 0 { return Text("Adds \(selected) series") }
            if outside == 0 { return Text("All \(selected) series already in this collection") }
            return Text(
                "Adds \(outside) series and skips \(target.holding) series already in this collection"
            )
        case .remove:
            if outside == 0 { return Text("Removes \(selected) series") }
            return Text(
                "Removes \(target.holding) series and skips \(outside) series not in this collection"
            )
        }
    }

    @ViewBuilder
    private var Empty: some View {
        switch mode {
        case .add:
            UnavailableView("No Collections", systemImage: "folder") {
                Text("Create a collection from the Library first.")
            }
        case .remove:
            UnavailableView("Not in Any Collection", systemImage: "folder") {
                Text("None of the selected series are in a collection.")
            }
        }
    }
}
