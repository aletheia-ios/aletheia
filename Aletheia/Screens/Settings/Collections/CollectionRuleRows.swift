//
//  CollectionRuleRows.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

enum RuleRow {
    static let height: CGFloat = 28
    static let action: CGFloat = 28
    static let pillPadding: CGFloat = 10
    static let glyphSpacing: CGFloat = 3
    static let chevronOpacity = 0.6
    static let searchable = 15
}

struct RuleGroupRow: View {
    let group: EditableGroup
    let depth: Int
    let indent: CGFloat
    let joiner: String?
    let issue: String?
    let canNest: Bool
    let onRemove: (() -> Void)?

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        HStack(spacing: 0) {
            if depth > 0 {
                Image(systemName: "arrow.turn.down.right")
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tertiary)
                    .frame(width: indent, height: RuleRow.height)

                if let joiner {
                    Text(joiner)
                        .font(.caption2)
                        .fontWeight(.heavy)
                        .foregroundStyle(.muted)
                        .fixedSize()
                        .padding(.trailing, RuleRow.glyphSpacing * 2)
                }
            }

            Menu {
                Picker("Match", selection: Binding(get: { group.op }, set: { group.op = $0 })) {
                    ForEach(RuleOperator.allCases, id: \.self) { op in
                        Text(op.label).tag(op)
                    }
                }
            } label: {
                HStack(spacing: RuleRow.glyphSpacing) {
                    Text(group.op.headline)
                        .font(.caption)
                        .fontWeight(.heavy)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .black))
                        .opacity(RuleRow.chevronOpacity)
                }
                .foregroundStyle(.brandText)
                .lineLimit(1)
                .padding(.horizontal, RuleRow.pillPadding)
                .frame(height: RuleRow.height)
                .background(Palette.Tone.brand.subtle, in: .capsule)
                .contentShape(.capsule)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("How these conditions combine")

            RuleIssueMarker(issue)

            Spacer(minLength: 0)

            Menu {
                Section("Add") {
                    Button("Condition", systemImage: "plus") {
                        group.children.append(.condition(EditableCondition()))
                    }

                    Button("Group", systemImage: "arrow.turn.down.right") {
                        group.children.append(.group(EditableGroup()))
                    }
                    .disabled(!canNest)
                }

                if let onRemove {
                    Button(
                        "Remove Group", systemImage: "trash", role: .destructive, action: onRemove)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(.muted)
                    .frame(width: RuleRow.action, height: RuleRow.height)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("Group actions")
        }
    }
}

struct RuleConditionRow: View {
    let condition: EditableCondition
    let vocabulary: [RuleField.Reference: [CollectionSettingsViewModel.Option]]
    let issue: String?
    let onDelete: () -> Void

    @Environment(\.dimensions) private var dimensions

    @State private var picking = false

    var body: some View {
        HStack(spacing: dimensions.spacing.space2) {
            Field

            Comparator

            if condition.comparator.needsValue {
                Value
            }

            RuleIssueMarker(issue)

            Spacer(minLength: 0)

            Image(systemName: "xmark")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(.tertiary)
                .frame(width: RuleRow.action, height: RuleRow.height)
                .contentShape(.rect)
                .tappable(action: onDelete)
                .accessibilityLabel("Remove condition")
        }
        .sheet(isPresented: $picking) {
            RuleValuePicker(
                title: condition.field.label,
                options: options,
                selection: Binding(get: { condition.text }, set: { condition.text = $0 })
            )
        }
    }

    private var Field: some View {
        Menu {
            Picker(
                "Field",
                selection: Binding(get: { condition.field }, set: { condition.adopt(field: $0) })
            ) {
                ForEach(RuleField.selectable) { field in
                    Text(field.label).tag(field)
                }
            }
        } label: {
            RulePill(condition.field.label)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
    }

    private var Comparator: some View {
        Menu {
            Picker(
                "Comparator",
                selection: Binding(
                    get: { condition.comparator }, set: { condition.comparator = $0 })
            ) {
                ForEach(condition.field.comparators, id: \.self) { comparator in
                    Text(comparator.label).tag(comparator)
                }
            }
        } label: {
            RulePill(condition.comparator.label, tone: .neutral)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var Value: some View {
        if condition.typesValue {
            TextField(
                "Text", text: Binding(get: { condition.text }, set: { condition.text = $0 })
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.brandText)
            .padding(.horizontal, RuleRow.pillPadding)
            .frame(height: RuleRow.height)
            .background(Palette.Tone.brand.subtle, in: .capsule)
        } else {
            Picked
        }
    }

    @ViewBuilder
    private var Picked: some View {
        switch condition.field.kind {
        case .choice:
            Menu {
                Picker(
                    "Value",
                    selection: Binding(
                        get: { condition.text }, set: { condition.text = $0 }
                    )
                ) {
                    ForEach(condition.field.choices, id: \.self) { raw in
                        Text(condition.field.label(for: raw)).tag(raw)
                    }
                }
            } label: {
                RulePill(
                    condition.text.isEmpty
                        ? "Choose" : condition.field.label(for: condition.text))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)

        case .reference:
            if options.count > RuleRow.searchable {
                Button {
                    picking = true
                } label: {
                    RulePill(label(for: condition.text))
                }
                .buttonStyle(.plain)
            } else {
                Menu {
                    Picker(
                        "Value",
                        selection: Binding(get: { condition.text }, set: { condition.text = $0 })
                    ) {
                        ForEach(options) { option in
                            Text(option.label).tag(option.value)
                        }
                    }
                } label: {
                    RulePill(label(for: condition.text))
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
            }

        case .number:
            Menu {
                Picker(
                    "Value",
                    selection: Binding(get: { condition.number }, set: { condition.number = $0 })
                ) {
                    ForEach(condition.field.numbers, id: \.self) { value in
                        Text(condition.field.label(for: value)).tag(value)
                    }
                }
            } label: {
                RulePill(condition.field.label(for: condition.number))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)

        case .date:
            DateValue

        case .flag:
            Menu {
                Picker(
                    "Value",
                    selection: Binding(
                        get: { condition.flag }, set: { condition.flag = $0 }
                    )
                ) {
                    Text("Yes").tag(true)
                    Text("No").tag(false)
                }
            } label: {
                RulePill(condition.flag ? "Yes" : "No")
            }
            .menuStyle(.button)
            .buttonStyle(.plain)

        case .text, .unsupported:
            EmptyView()
        }
    }

    @ViewBuilder
    private var DateValue: some View {
        if condition.comparator == .within {
            Menu {
                Picker(
                    "Value",
                    selection: Binding(get: { condition.number }, set: { condition.number = $0 })
                ) {
                    ForEach([7, 14, 30, 90, 180, 365], id: \.self) { days in
                        Text("^[\(days) day](inflect: true)").tag(days)
                    }
                }
            } label: {
                RulePill("^[\(condition.number) day](inflect: true)")
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
        } else {
            DatePicker(
                "Value",
                selection: Binding(get: { condition.date }, set: { condition.date = $0 }),
                displayedComponents: .date
            )
            .labelsHidden()
        }
    }

    private var options: [CollectionSettingsViewModel.Option] {
        guard condition.field != .tracker else {
            return Tracker.allCases.map { .init(label: $0.name, value: $0.rawValue) }
        }

        guard let reference = condition.field.reference else { return [] }
        return vocabulary[reference] ?? []
    }

    private func label(for value: String) -> String {
        guard !value.isEmpty else { return "Choose" }
        return options.first { $0.value == value }?.label ?? value
    }
}

struct RuleIssueMarker: View {
    let issue: String?

    init(_ issue: String?) {
        self.issue = issue
    }

    var body: some View {
        if let issue {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(Palette.Tone.warning.text)
                .frame(height: RuleRow.height)
                .padding(.leading, RuleRow.glyphSpacing * 2)
                .accessibilityLabel(issue)
        }
    }
}

struct RulePill: View {
    let label: LocalizedStringKey
    let tone: Palette.Tone

    @Environment(\.dimensions) private var dimensions

    init(_ label: LocalizedStringKey, tone: Palette.Tone = .brand) {
        self.label = label
        self.tone = tone
    }

    init(_ label: String, tone: Palette.Tone = .brand) {
        self.label = LocalizedStringKey(label)
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: RuleRow.glyphSpacing) {
            Text(label)
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(1)

            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .opacity(RuleRow.chevronOpacity)
        }
        .foregroundStyle(tone.text)
        .padding(.horizontal, RuleRow.pillPadding)
        .frame(height: RuleRow.height)
        .background(tone.subtle, in: .capsule)
        .contentShape(.capsule)
    }
}
