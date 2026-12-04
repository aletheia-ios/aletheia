//
//  MigrationMatchView.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/9/2026.
//

import SwiftUI

private enum MatchLayout {
    static let chosenCoverWidth: CGFloat = 34
    static let candidateWidth: CGFloat = 82
    static let coverAspect: CGFloat = 11 / 16
    static let tileSize: CGFloat = 52
    static let tileIconSize: CGFloat = 22
    static let tint: Double = 0.25
    static let fill: Double = 0.1
    static let swap: Animation = .spring(response: 0.35, dampingFraction: 0.8)
}

struct MigrationMatchView: View {
    let candidates: [MigrationCandidate]
    let selected: MigrationCandidate?
    let sourcesBySlug: [String: Source]
    let onSelect: (MigrationCandidate) -> Void

    @Environment(\.dimensions) private var dimensions
    @State private var activeSlug: String?

    var body: some View {
        let grouped = MigrationCandidate.grouped(candidates)
        let active = active(in: grouped)
        let shown = grouped.first { $0.slug == active }?.candidates ?? []

        return VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            if let selected {
                Chosen(selected)
            }

            if grouped.count > 1 {
                Tiles(grouped, active: active)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: dimensions.spacing.space8) {
                    ForEach(shown) { candidate in
                        Candidate(candidate)
                            .transition(.opacity)
                    }
                }
            }
        }
        .animation(MatchLayout.swap, value: active)
        .animation(MatchLayout.swap, value: selected)
    }

    private func Chosen(_ selected: MigrationCandidate) -> some View {
        let position = (candidates.firstIndex(of: selected) ?? 0) + 1

        return HStack(spacing: dimensions.spacing.space8) {
            Cover(selected.cover, slug: selected.sourceSlug, width: MatchLayout.chosenCoverWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(selected.title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)

                HStack(spacing: dimensions.spacing.space4) {
                    if let icon = sourcesBySlug[selected.sourceSlug]?.descriptor.icon {
                        SourceIcon(icon, size: dimensions.size.icon16)
                    }

                    Text(name(selected.sourceSlug))

                    if candidates.count > 1 {
                        Text(verbatim: "·")
                        Text("\(position) of \(candidates.count)")
                            .monospacedDigit()
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 0)

            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.success)
        }
        .padding(dimensions.spacing.space8)
        .background(
            Palette.success.opacity(MatchLayout.tint),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Chosen: \(selected.title) on \(name(selected.sourceSlug))")
    }

    private func Tiles(_ grouped: [MigrationCandidate.Group], active: String?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: dimensions.spacing.space8) {
                ForEach(grouped) { group in
                    Tile(group, active: group.slug == active)
                }
            }
        }
    }

    private func Tile(_ group: MigrationCandidate.Group, active: Bool) -> some View {
        VStack(spacing: dimensions.spacing.space2) {
            if let icon = sourcesBySlug[group.slug]?.descriptor.icon {
                SourceIcon(icon, size: MatchLayout.tileIconSize)
            } else {
                Image(systemName: "puzzlepiece.extension")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: MatchLayout.tileIconSize, height: MatchLayout.tileIconSize)
            }

            Text("\(group.candidates.count)")
                .font(.caption2)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(
                    active ? AnyShapeStyle(Palette.brandText) : AnyShapeStyle(.secondary))
        }
        .frame(width: MatchLayout.tileSize, height: MatchLayout.tileSize)
        .background(
            active ? Palette.brand.opacity(MatchLayout.tint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .background(
            .primary.opacity(MatchLayout.fill),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .contentShape(.rect)
        .tappable { activeSlug = group.slug }
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel("\(name(group.slug)), \(group.candidates.count) results")
    }

    private func Candidate(_ candidate: MigrationCandidate) -> some View {
        SourceCard(
            stub: candidate.stub,
            source: sourcesBySlug[candidate.sourceSlug],
            selected: candidate == selected
        )
        .frame(width: MatchLayout.candidateWidth)
        .animation(.settle, value: candidate == selected)
        .contentShape(.rect)
        .tappable { onSelect(candidate) }
    }

    private func name(_ slug: String) -> String {
        sourcesBySlug[slug]?.descriptor.name ?? slug
    }

    private func active(in grouped: [MigrationCandidate.Group]) -> String? {
        if let activeSlug, grouped.contains(where: { $0.slug == activeSlug }) { return activeSlug }
        return selected?.sourceSlug ?? grouped.first?.slug
    }
}

struct MigrationCover: View {
    let url: URL?
    var slug: String? = nil
    var sourceID: Int64? = nil
    let width: CGFloat

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        Color.clear
            .aspectRatio(MatchLayout.coverAspect, contentMode: .fit)
            .frame(width: width)
            .overlay {
                if let url {
                    CoverImage(
                        url: url, slug: slug, sourceID: sourceID,
                        decode: .fill(CGSize(width: width, height: width / MatchLayout.coverAspect))
                    )
                } else {
                    Rectangle()
                        .fill(.primary.opacity(MatchLayout.fill))
                        .overlay {
                            Image(systemName: "photo")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                }
            }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
            .clipped()
    }
}

extension MigrationMatchView {
    fileprivate func Cover(_ url: URL?, slug: String?, width: CGFloat) -> some View {
        MigrationCover(url: url, slug: slug, width: width)
    }
}
