//
//  CollectionRebuildScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

struct CollectionRebuildScreen: View {
    let vm: CollectionSettingsViewModel
    let collection: CollectionRecord

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var showingFilters = false
    @State private var pushes = 0

    private enum Layout {
        static let coverWidth: CGFloat = 58
        static let coverAspect: CGFloat = 11 / 16
        static let coverSample = CGSize(width: coverWidth, height: coverWidth / coverAspect)
        static let strikeOpacity = 0.7
    }

    var body: some View {
        List {
            if vm.isLoadingPreview {
                Spinner()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else if groups.isEmpty {
                UnavailableView("Nothing to Rebuild", systemImage: "line.3.horizontal.decrease") {
                    Text("These filters match nothing, and the collection is empty.")
                } actions: {
                    if collection.ruleEnabled {
                        Button("Edit Filters") {
                            pushes += 1
                            showingFilters = true
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else if !hasChanges {
                UnavailableView("Already Up to Date", systemImage: "checkmark.circle") {
                    Text("This collection already holds exactly what the filters match.")
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.rows) { row in
                            Row(row)
                        }
                    } header: {
                        Text(group.letter)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Rebuild")
        .navigationSubtitle(summary)
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingFilters) {
            CollectionRuleScreen(vm: vm, collection: collection)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Rebuild", role: .destructive) { rebuild() }
                    .fontWeight(.semibold)
                    .disabled(vm.isLoadingPreview || vm.isSaving || !hasChanges)
            }
        }
        .task {
            guard let id = collection.id else { return }
            await vm.loadPreview(for: id)
        }
    }

    private func rebuild() {
        guard let id = collection.id else { return }

        Task {
            await vm.rebuild(id)
            dismiss()
        }
    }

    private var hasChanges: Bool {
        vm.preview.contains { $0.change != .kept }
    }

    private var summary: Text {
        let added = vm.preview.count { $0.change == .added }
        let removed = vm.preview.count { $0.change == .removed }

        if added == 0 && removed == 0 {
            return Text("Nothing changes")
        }

        if removed == 0 {
            return Text("^[\(added) series](inflect: true) added")
        }

        if added == 0 {
            return Text("^[\(removed) series](inflect: true) removed")
        }

        return Text("\(added) added, \(removed) removed")
    }
}

extension CollectionRebuildScreen {
    fileprivate struct Group: Identifiable {
        let letter: String
        let rows: [CollectionSettingsViewModel.Preview]
        var id: String { letter }
    }

    fileprivate var groups: [Group] {
        let sorted = vm.preview.sorted {
            $0.member.title.localizedCaseInsensitiveCompare($1.member.title) == .orderedAscending
        }

        return Dictionary(grouping: sorted) { Self.letter(for: $0.member.title) }
            .map { Group(letter: $0.key, rows: $0.value) }
            .sorted { $0.letter < $1.letter }
    }

    fileprivate static func letter(for title: String) -> String {
        guard let first = title.trimmingCharacters(in: .whitespaces).first,
            let folded = String(first).folding(
                options: [.diacriticInsensitive, .caseInsensitive], locale: .current
            ).uppercased().first,
            folded.isLetter, folded.isASCII
        else { return "#" }

        return String(folded)
    }

    fileprivate func Row(_ row: CollectionSettingsViewModel.Preview) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            CoverImage(
                url: row.member.cover, sourceID: row.member.sourceId,
                decode: .fill(Layout.coverSample)
            )
            .frame(width: Layout.coverWidth)
            .aspectRatio(Layout.coverAspect, contentMode: .fit)
            .clipped()
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))

            Text(row.member.title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(tone(row.change)?.text ?? .textPrimary)
                .strikethrough(row.change == .removed, color: Palette.Tone.danger.text)
                .opacity(row.change == .removed ? Layout.strikeOpacity : 1)
                .lineLimit(2)

            Spacer(minLength: 0)

            if let glyph = glyph(row.change) {
                Image(systemName: glyph)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(tone(row.change)?.text ?? .secondary)
            }
        }
        .listRowBackground(tone(row.change)?.subtle ?? Color(.secondarySystemGroupedBackground))
    }

    fileprivate func tone(_ change: CollectionSettingsViewModel.Change) -> Palette.Tone? {
        switch change {
        case .added: .success
        case .removed: .danger
        case .kept: nil
        }
    }

    fileprivate func glyph(_ change: CollectionSettingsViewModel.Change) -> String? {
        switch change {
        case .added: "plus"
        case .removed: "minus"
        case .kept: nil
        }
    }
}
