//
//  ChangelogScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct ChangelogScreen: View {
    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions

    @State private var applied: DatabaseVersion?
    @State private var opened: Set<String> = Set(Changelog.releases.prefix(1).map(\.id))
    @State private var openedFixes: Set<String> = []

    private enum Layout {
        static let foldedRotation: Double = -90
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                ForEach(Changelog.releases) { release in
                    Release(release)
                }

                Revisions

                Schema
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: opened)
        .sensoryFeedback(.impact(weight: .light), trigger: openedFixes)
        .navigationTitle("Changelog")
        .task { applied = try? database.appliedSchema() }
    }

    private func Release(
        _ release: Changelog.Release, in revision: Changelog.Revision? = nil
    ) -> some View {
        let key = revision.map { "\($0.id)-" + release.id } ?? release.id
        let open = opened.contains(key)

        return VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                SectionHeader(title: revision?.label(release) ?? release.version.number) {
                    if revision == nil, release.version == current {
                        Badge(text: "Installed", tone: .success, size: .compact)
                    }

                    Chevron(folded: !open)
                }

                let date = release.date.formatted(date: .abbreviated, time: .omitted)
                Group {
                    if open {
                        Text(date)
                    } else {
                        Text("\(date) · ^[\(release.notes.count) change](inflect: true)")
                    }
                }
                .font(.caption)
                .foregroundStyle(.muted)
            }
            .contentShape(.rect)
            .tappable {
                withAnimation(.snappy) { opened.formSymmetricDifference([key]) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(open ? "Expanded" : "Collapsed")

            if open {
                VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                    ForEach(Changelog.Kind.allCases, id: \.self) { kind in
                        KindGroup(kind, notes: release.notes.filter { $0.kind == kind }, key: key)
                    }
                }
                .padding(.top, dimensions.spacing.space8)
            }
        }
    }

    @ViewBuilder
    private func KindGroup(
        _ kind: Changelog.Kind, notes: [Changelog.Note], key: String
    ) -> some View {
        if !notes.isEmpty {
            let foldable = kind == .fixed
            let open = !foldable || openedFixes.contains(key)

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space8) {
                    Label(title(kind), systemImage: symbol(kind))
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundStyle(tone(kind).text)
                        .padding(.horizontal, dimensions.spacing.space8)
                        .padding(.vertical, dimensions.spacing.space2)
                        .background(tone(kind).subtle, in: .capsule)

                    Text("\(notes.count)")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.muted)

                    if foldable {
                        Spacer(minLength: 0)
                        Chevron(folded: !open)
                    }
                }
                .contentShape(.rect)
                .modifier(
                    FoldTap(enabled: foldable) {
                        withAnimation(.snappy) { openedFixes.formSymmetricDifference([key]) }
                    }
                )
                .accessibilityElement(children: .combine)

                if open {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                        ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                            if index > 0 { Divider() }
                            Entry(note, tint: tone(kind).text)
                        }
                    }
                    .padding(dimensions.spacing.space16)
                    .background(
                        Palette.surface,
                        in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                    )
                }
            }
        }
    }

    private var Revisions: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
            Text("Earlier Revisions")
                .font(.footnote)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.top, dimensions.spacing.space8)

            ForEach(Changelog.revisions) { revision in
                Revision(revision)
            }
        }
    }

    private func Revision(_ revision: Changelog.Revision) -> some View {
        let open = opened.contains(revision.id)

        return VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                SectionHeader(title: revision.id) {
                    Chevron(folded: !open)
                }

                Text(
                    "\(span(revision)) · \(revision.stack) · ^[\(revision.releases.count) release](inflect: true)"
                )
                .font(.caption)
                .foregroundStyle(.muted)
            }
            .contentShape(.rect)
            .tappable {
                withAnimation(.snappy) { opened.formSymmetricDifference([revision.id]) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(open ? "Expanded" : "Collapsed")

            if open {
                VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                    ForEach(revision.releases) { release in
                        Release(release, in: revision)
                    }
                }
                .padding(.top, dimensions.spacing.space8)
            }
        }
    }

    private func span(_ revision: Changelog.Revision) -> String {
        let start = revision.started
        let end = revision.releases.map(\.date).max() ?? start
        let calendar = Calendar.current
        let sameYear =
            calendar.component(.year, from: start) == calendar.component(.year, from: end)
        let sameMonth =
            sameYear
            && calendar.component(.month, from: start) == calendar.component(.month, from: end)
        let full = Date.FormatStyle().month(.abbreviated).year()

        if sameMonth { return start.formatted(full) }
        if sameYear {
            return "\(start.formatted(.dateTime.month(.abbreviated))) - \(end.formatted(full))"
        }
        return "\(start.formatted(full)) - \(end.formatted(full))"
    }

    private func title(_ kind: Changelog.Kind) -> String {
        switch kind {
        case .added: "NEW"
        case .changed: "IMPROVED"
        case .fixed: "FIXED"
        }
    }

    private func symbol(_ kind: Changelog.Kind) -> String {
        switch kind {
        case .added: "sparkles"
        case .changed: "arrow.up.circle.fill"
        case .fixed: "wrench.and.screwdriver.fill"
        }
    }

    private func tone(_ kind: Changelog.Kind) -> Palette.Tone {
        switch kind {
        case .added: .brand
        case .changed: .success
        case .fixed: .neutral
        }
    }

    private func Chevron(folded: Bool) -> some View {
        Image(systemName: "chevron.down")
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .rotationEffect(.degrees(folded ? Layout.foldedRotation : 0))
    }

    private var current: DatabaseVersion? {
        DatabaseVersion(marketing: Constants.App.version)
    }

    @ViewBuilder
    private var Schema: some View {
        if let applied {
            Text("Database at \(applied.description)")
                .font(.caption)
                .foregroundStyle(.muted)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, dimensions.spacing.space8)
        }
    }

    private func Entry(_ note: Changelog.Note, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space12) {
            Image(systemName: note.symbol)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .frame(width: dimensions.size.icon20)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(note.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.textPrimary)

                Text(note.text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct FoldTap: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.tappable(action: action)
        } else {
            content
        }
    }
}
