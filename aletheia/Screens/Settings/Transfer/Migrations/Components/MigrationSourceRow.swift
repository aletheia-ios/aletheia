//
//  MigrationSourceRow.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import SwiftUI

struct MigrationSourceRow: View {
    let source: Source
    let facts: MigrationSourceFacts?
    let selected: Bool
    var stats = false

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let iconSize: CGFloat = 32
        static let tint: Double = 0.3
        static let pillFill: Double = 0.08
        static let rule: CGFloat = 1
        static let ruleOpacity = 0.1
    }

    private var descriptor: SourceDescriptor { source.descriptor }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                SourceIcon(
                    descriptor.icon, size: Layout.iconSize,
                    cornerRadius: dimensions.radius.radius8)

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(descriptor.name)
                        .font(.subheadline)
                        .fontWeight(.medium)

                    HStack(spacing: dimensions.spacing.space4) {
                        if !descriptor.displayedVersion.isEmpty {
                            Pill("v\(descriptor.displayedVersion)", tone: nil)
                        }

                        if descriptor.adultOnly {
                            Pill("18+", tone: .danger)
                        }

                        Text(descriptor.languages.map(\.flag).joined())
                            .font(.caption2)
                    }

                    if !identity.isEmpty {
                        Text(identity)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 0)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Palette.brand)
                        .transition(.scale.combined(with: .opacity))
                }
            }

            if stats {
                Strip
            }
        }
        .padding(dimensions.spacing.space12)
        .background(
            selected ? Palette.brand.opacity(Layout.tint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func Pill(_ label: String, tone: Palette.Tone?) -> some View {
        Text(label)
            .font(.caption2)
            .fontWeight(.medium)
            .monospacedDigit()
            .foregroundStyle(tone.map { AnyShapeStyle($0.text) } ?? AnyShapeStyle(.secondary))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.vertical, dimensions.spacing.space2)
            .background(
                tone.map { AnyShapeStyle($0.subtle) }
                    ?? AnyShapeStyle(.primary.opacity(Layout.pillFill)),
                in: .capsule
            )
    }

    private var Strip: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Rectangle()
                .fill(.primary.opacity(Layout.ruleOpacity))
                .frame(height: Layout.rule)

            HStack(spacing: dimensions.spacing.space24) {
                Figure((facts?.series ?? 0).formatted(), label: "Series")
                Figure((facts?.read ?? 0).formatted(), label: "Chapters Read")
            }
        }
        .padding(.leading, Layout.iconSize + dimensions.spacing.space12)
    }

    private func Figure(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .contentTransition(.numericText())

            Text(label)
                .font(.caption)
                .foregroundStyle(.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var identity: String {
        facts.map { descriptor.displayedIdentity(list: $0.list) }
            ?? descriptor.displayedShortFingerprint
    }
}
