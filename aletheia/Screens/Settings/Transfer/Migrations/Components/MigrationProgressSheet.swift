//
//  MigrationProgressSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 15/10/2026.
//

import Charts
import SwiftUI

private enum ProgressLayout {
    static let donutSize: CGFloat = 180
    static let donutInner: CGFloat = 0.64
    static let donutInset: CGFloat = 1.5
    static let donutCorner: CGFloat = 4
    static let dot: CGFloat = 8
    static let remainingOpacity = 0.12
    static let iconSize: CGFloat = 28
}

struct MigrationProgressSheet<Entry: MigrationEntry>: View {
    let composer: MigrationComposer<Entry>
    let title: String
    let from: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dimensions) private var dimensions

    private struct Slice: Identifiable, Equatable {
        let label: String
        let count: Int
        let color: Color

        var id: String { label }
    }

    private var slices: [Slice] {
        var slices = [
            Slice(label: "Saved", count: composer.count(for: .saved), color: Palette.success)
        ]
        if composer.filters.contains(.precheckMatched) {
            slices.append(
                Slice(
                    label: composer.label(for: .precheckMatched),
                    count: composer.count(for: .precheckMatched), color: Palette.brand))
        }
        slices.append(
            Slice(label: "Skipped", count: composer.count(for: .failed), color: Palette.muted))
        slices.append(
            Slice(
                label: "Remaining", count: composer.count(for: .remaining),
                color: .primary.opacity(ProgressLayout.remainingOpacity)))
        return slices
    }

    private var searched: Int {
        composer.rows.count { !$0.precheckMatched && $0.match != .idle }
    }

    private var searchable: Int {
        composer.rows.count { !$0.precheckMatched }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                    Overview
                    Searched
                    Sources
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space16)
            }
            .scrollIndicators(.hidden)
            .navigationTitle(title)
            .navigationSubtitle(from)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .animation(.settle, value: slices)
    }

    private var Overview: some View {
        HStack(spacing: dimensions.spacing.space24) {
            ZStack {
                Chart(slices.filter { $0.count > 0 }) { slice in
                    SectorMark(
                        angle: .value("Series", slice.count),
                        innerRadius: .ratio(ProgressLayout.donutInner),
                        angularInset: ProgressLayout.donutInset
                    )
                    .foregroundStyle(slice.color)
                    .cornerRadius(ProgressLayout.donutCorner)
                }
                .chartLegend(.hidden)

                VStack(spacing: dimensions.spacing.space2) {
                    Text(composer.savedCount.formatted())
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("of \(composer.rows.count) saved")
                        .font(.caption)
                        .foregroundStyle(.muted)
                }
            }
            .frame(width: ProgressLayout.donutSize, height: ProgressLayout.donutSize)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(composer.savedCount) of \(composer.rows.count) saved")

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                ForEach(slices) { slice in
                    Legend(slice)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func Legend(_ slice: Slice) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Circle()
                .fill(slice.color)
                .frame(width: ProgressLayout.dot, height: ProgressLayout.dot)

            Text(slice.label)
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer(minLength: dimensions.spacing.space8)

            Text(slice.count.formatted())
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }

    private var Searched: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack {
                Text("Searched")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(searched) of \(searchable)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            ProgressView(value: Double(searched), total: Double(max(searchable, 1)))
                .tint(.brand)
        }
        .padding(dimensions.spacing.space12)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }

    private var Sources: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Searching")

            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                ForEach(composer.selectedSources, id: \.descriptor.slug) { source in
                    HStack(spacing: dimensions.spacing.space12) {
                        SourceIcon(
                            source.descriptor.icon, size: ProgressLayout.iconSize,
                            cornerRadius: dimensions.radius.radius8)

                        Text(source.descriptor.name)
                            .font(.subheadline)

                        Spacer(minLength: 0)

                        if !source.descriptor.displayedVersion.isEmpty {
                            Text("v\(source.descriptor.displayedVersion)")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.muted)
                        }
                    }
                }
            }
            .padding(dimensions.spacing.space12)
            .background(
                Palette.surface,
                in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        }
    }
}
