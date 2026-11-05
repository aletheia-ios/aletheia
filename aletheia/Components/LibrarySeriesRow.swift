//
//  LibrarySeriesRow.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/9/2026.
//

import SwiftUI

private enum Layout {
    static let coverWidth: CGFloat = 78
    static let minHeight: CGFloat = 78 * 16 / 11
}

struct LibrarySeriesRow<Trailing: View>: View {
    let title: String
    var detail: Text? = nil
    var cover: URL? = nil
    var path: String? = nil
    var referer: URL? = nil
    var slug: String? = nil
    var sourceID: Int64? = nil
    var zoom: ZoomSource? = nil
    var style: Style = .plain
    var titleLines: Int = 2
    var dimmed: Bool = false
    var obscured: Bool = false
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor

    enum Style {
        case plain, card
    }

    var body: some View {
        HStack(spacing: 0) {
            Cover

            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .lineLimit(titleLines)
                        .foregroundStyle(
                            dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))

                    if let detail {
                        detail
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                trailing()
            }
            .padding(dimensions.spacing.space12)
        }
        .frame(minHeight: Layout.minHeight)
        .background(fill, in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .clipShape(clip)
        .contentShape(.rect)
    }

    private var fill: AnyShapeStyle {
        switch style {
        case .plain: AnyShapeStyle(.clear)
        case .card: AnyShapeStyle(Palette.surface)
        }
    }

    private var clip: AnyShape {
        switch style {
        case .plain: AnyShape(.rect)
        case .card: AnyShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        }
    }

    private var Cover: some View {
        CoverImage(
            url: compositor.assets.local(for: path) ?? cover,
            referer: referer,
            slug: slug,
            sourceID: sourceID,
            downsampleSize: CGSize(width: Layout.coverWidth, height: Layout.minHeight)
        )
        .frame(width: Layout.coverWidth)
        .frame(maxHeight: .infinity)
        .clipped()
        .obscured(obscured)
        .zoomSource(zoom)
    }
}

extension LibrarySeriesRow where Trailing == EmptyView {
    init(
        title: String,
        detail: Text? = nil,
        cover: URL? = nil,
        path: String? = nil,
        referer: URL? = nil,
        slug: String? = nil,
        sourceID: Int64? = nil,
        zoom: ZoomSource? = nil,
        style: Style = .plain,
        titleLines: Int = 2,
        dimmed: Bool = false,
        obscured: Bool = false
    ) {
        self.init(
            title: title,
            detail: detail,
            cover: cover,
            path: path,
            referer: referer,
            slug: slug,
            sourceID: sourceID,
            zoom: zoom,
            style: style,
            titleLines: titleLines,
            dimmed: dimmed,
            obscured: obscured
        ) { EmptyView() }
    }
}

#if DEBUG

    private enum RowVariation: Int, CaseIterable {
        case card, plain, longTitle, oneLine, dimmed, bare

        var name: String {
            switch self {
            case .card: "Card"
            case .plain: "Plain"
            case .longTitle: "Long title"
            case .oneLine: "One line"
            case .dimmed: "Dimmed"
            case .bare: "Bare"
            }
        }

        var caption: String {
            switch self {
            case .card: "card with trailing text"
            case .plain: "plain rows, no background"
            case .longTitle: "wraps to the two-line limit"
            case .oneLine: "one line + time"
            case .dimmed: "deleted series"
            case .bare: "title only, min height"
            }
        }
    }

    private struct LibrarySeriesRowPreview: View {
        @State private var variation: RowVariation = .card

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(variation.caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Rows
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle(variation.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            let all = RowVariation.allCases
                            let next = (variation.rawValue + 1) % all.count
                            withAnimation(.settle) { variation = all[next] }
                        } label: {
                            Image(systemName: "chevron.forward")
                        }
                        .accessibilityLabel("Next variation")
                    }
                }
            }
        }

        @ViewBuilder
        private var Rows: some View {
            switch variation {
            case .card:
                LibrarySeriesRow(
                    title: "Vagabond",
                    detail: Text("^[\(37) chapter](inflect: true) - 8% of total"),
                    style: .card
                ) {
                    Text("412 MB")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

            case .plain:
                VStack(spacing: 0) {
                    LibrarySeriesRow(title: "Berserk")
                    LibrarySeriesRow(title: "Blame!", detail: Text("Not in your library"))
                    LibrarySeriesRow(title: "Dorohedoro")
                }

            case .longTitle:
                LibrarySeriesRow(
                    title:
                        "That Time I Got Reincarnated as a Slime and Nobody Told Me the Title Would Be This Long",
                    detail: Text("Not in your library"),
                    style: .card
                )

            case .oneLine:
                LibrarySeriesRow(
                    title:
                        "That Time I Got Reincarnated as a Slime and Nobody Told Me the Title Would Be This Long",
                    detail: Text("2 finished - 48 pages - 51m"),
                    style: .card,
                    titleLines: 1
                ) {
                    Text("21:04")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

            case .dimmed:
                LibrarySeriesRow(
                    title: "Removed Series",
                    detail: Text("1 finished - 12 pages - 8m"),
                    style: .card,
                    titleLines: 1,
                    dimmed: true
                ) {
                    Text("09:12")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

            case .bare:
                LibrarySeriesRow(title: "Akira", style: .card)
            }
        }
    }

    #Preview("Variations") {
        LibrarySeriesRowPreview()
    }

#endif
