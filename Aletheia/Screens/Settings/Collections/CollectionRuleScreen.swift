//
//  CollectionRuleScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

struct CollectionRuleScreen: View {
    let vm: CollectionSettingsViewModel
    let collection: CollectionRecord

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var root: EditableGroup
    @State private var confirmingHidden = false
    @State private var hiddenCount = 0
    @State private var missing: Set<RuleResolver.Key> = []
    @State private var names: [String: String] = [:]

    init(vm: CollectionSettingsViewModel, collection: CollectionRecord) {
        self.vm = vm
        self.collection = collection
        _root = State(initialValue: EditableGroup(Rule.decode(collection.rule)))
    }

    private enum Layout {
        static let maxDepth = 3
        static let indent: CGFloat = 24
        static let rowSpacing: CGFloat = 10
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Summary")

                    Sentence
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(dimensions.spacing.space12)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: .rect(
                                cornerRadius: dimensions.radius.radius12, style: .continuous)
                        )
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Conditions")

                    VStack(alignment: .leading, spacing: Layout.rowSpacing) {
                        ForEach(rows) { row in
                            Row(row)
                                .padding(.leading, CGFloat(row.depth) * Layout.indent)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(dimensions.spacing.space12)
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                    )
                }

                if !issues.isEmpty {
                    Banner(
                        title: Text("^[\(issues.count) problem](inflect: true) with these filters"),
                        message: Text(
                            issues.values.map(\.message).sorted().joined(separator: "\n")),
                        systemImage: "exclamationmark.triangle"
                    )
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Smart Filters")
        .navigationSubtitle(collection.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Save") { save() }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
            }
        }
        .task {
            await vm.loadVocabulary()
            missing = await vm.missing(in: root.rule())
            names = await vm.sourceNames(for: missing)
        }
        .alert("Hidden Collection", isPresented: $confirmingHidden) {
            Button("Save") { commit() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "\(Text("^[\(hiddenCount) series](inflect: true) match these filters.")) \(consequences)"
            )
        }
    }

    private var hidesActivity: Bool {
        collection.activityVisibility == .hidden
    }

    private var consequences: Text {
        let home =
            collection.hideFromHome
            ? Text("They will stop appearing on Home, including in Continue Reading. ")
            : Text(verbatim: "")
        let activity =
            hidesActivity
            ? Text("They will leave Activity and every reading total. ") : Text(verbatim: "")
        let picks =
            collection.hideFromRecommendations
            ? Text("They will no longer be used for recommendations.") : Text(verbatim: "")
        return Text("\(home)\(activity)\(picks)")
    }

    private var blocking: Bool {
        issues.contains { $0.value.blocks }
    }

    private var canSave: Bool {
        !vm.isSaving && !root.children.isEmpty && !blocking
    }

    private func save() {
        guard collection.hideFromHome || hidesActivity || collection.hideFromRecommendations
        else {
            commit()
            return
        }

        Task {
            hiddenCount = await vm.matchCount(for: root.rule())
            confirmingHidden = true
        }
    }

    private func commit() {
        guard let id = collection.id else { return }
        let rule = root.rule()

        Task {
            await vm.setRule(rule, for: id)
            dismiss()
        }
    }

    @ViewBuilder
    private var Sentence: some View {
        if root.sentence.isEmpty {
            Text("Add a condition to see the rule written as a sentence.")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Automatically adds series where \(root.sentence).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func Row(_ row: EditorRow) -> some View {
        switch row.kind {
        case .group(let group, let parent):
            RuleGroupRow(
                group: group,
                depth: row.depth,
                indent: Layout.indent,
                joiner: parent?.op.word(at: row.index),
                issue: issues[group.id]?.message,
                canNest: row.depth + 1 < Layout.maxDepth,
                onRemove: parent.map { owner in
                    { owner.children.removeAll { $0.id == group.id } }
                }
            )

        case .condition(let condition, let parent):
            RuleConditionRow(
                condition: condition,
                vocabulary: vm.vocabulary,
                issue: issues[condition.id]?.message
            ) {
                parent.children.removeAll { $0.id == condition.id }
            }
        }
    }

    private var rows: [EditorRow] {
        EditorRow.flatten(root, depth: 0, index: 0, parent: nil)
    }

    private var issues: [UUID: RuleIssue] {
        RuleValidation.issues(in: root, missing: missing, names: names)
    }
}
