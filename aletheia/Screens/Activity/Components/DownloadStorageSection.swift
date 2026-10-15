//
//  DownloadStorageSection.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import Charts
import Kingfisher
import SwiftUI
import Tagged

struct DownloadStorageSection: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Namespace private var zoom

    let vm: DownloadStorageViewModel?
    @State private var selectedContributor: String?
    @State private var deletingSeries: SeriesStorage?

    init(vm: DownloadStorageViewModel?) {
        self.vm = vm
    }

    private enum Layout {
        static let coverHeight: CGFloat = 100 * 16 / 11
        static let stripHeight: CGFloat = 4
        static let minRun: CGFloat = 2
        static let fillOpacity = 0.05
        static let skeletonFillOpacity = 0.1
        static let skeletonRows = 6

        static let maxContributors = 6
        static let donutMinimumShare = 0.03
        static let donutSize: CGFloat = 130
        static let legendDot: CGFloat = 8
        static let legendHeight: CGFloat = 130

        static let donutTrackInner = 0.55
        static let donutTrackOuter = 0.95
        static let donutTrackInset: CGFloat = 4
        static let donutTrackCornerRadius: CGFloat = 6
        static let donutTrackOpacity = 0.2

        static let donutValueInnerUnselected = 0.60
        static let donutValueOuterUnselected = 0.85
        static let donutValueInnerSelected = 0.55
        static let donutValueOuterSelected = 0.98
        static let donutValueInset: CGFloat = 6
        static let donutValueCornerRadius: CGFloat = 8
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.snapshot == nil {
                .pending
            } else if vm.snapshot?.isEmpty == true {
                .empty
            } else {
                .content
            }
        } else {
            .pending
        }
    }

    var body: some View {
        Group {
            switch phase {
            case .content:
                if let snapshot = vm?.snapshot {
                    Content(snapshot)
                        .transition(.opacity)
                }
            case .empty:
                ContentUnavailableView(
                    "No Downloads Yet",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Series you download chapters for will show up here by size.")
                )
                .transition(.opacity)
            case .failed:
                if let vm, let failure = vm.failure {
                    ContentUnavailableView {
                        Label(failure.title, systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(failure.message)
                    } actions: {
                        if failure.isRetryable {
                            Button("Try Again") { vm.retry() }
                                .buttonStyle(.glassProminent)
                        }
                    }
                }
            case .pending:
                Skeleton
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .alert(
            deleteSeriesTitle,
            isPresented: Binding(
                get: { deletingSeries != nil }, set: { if !$0 { deletingSeries = nil } })
        ) {
            Button("Delete Downloads", role: .destructive) {
                guard let id = deletingSeries?.id else { return }
                deletingSeries = nil
                compositor.downloads.delete(for: id)
            }
            Button("Cancel", role: .cancel) { deletingSeries = nil }
        } message: {
            Text("This can't be undone.")
        }
    }

    private var deleteSeriesTitle: String {
        let count = deletingSeries?.chapterCount ?? 0
        return "Delete \(count) Downloaded \(count == 1 ? "Chapter" : "Chapters")?"
    }
}

// MARK: - Content

extension DownloadStorageSection {
    fileprivate func Content(_ series: [SeriesStorage]) -> some View {
        let total = series.reduce(0) { $0 + $1.bytes }
        let contributors = Self.contributors(from: series, total: total)
        let visible = contributors.first { $0.id == selectedContributor }?.members ?? series

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                Tile(
                    label: "Storage",
                    value: ByteCountFormatter.string(fromByteCount: total, countStyle: .file))
                Tile(label: "Series", value: "\(series.count)")
                Tile(label: "Chapters", value: "\(series.reduce(0) { $0 + $1.chapterCount })")
            }

            if !contributors.isEmpty {
                SmallContributors(contributors)
                    .padding(.top, dimensions.spacing.space24)
            }

            VStack(spacing: dimensions.spacing.space16) {
                ForEach(visible) { item in
                    Row(item, total: total)
                }
            }
            .animation(.settle, value: selectedContributor)
        }
    }

    fileprivate func Tile(label: String, value: String) -> some View {
        VStack(spacing: dimensions.spacing.space4) {
            Text(value)
                .font(.title3)
                .fontWeight(.bold)

            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12))
    }

    fileprivate static func contributors(from series: [SeriesStorage], total: Int64)
        -> [Contributor]
    {
        guard total > 0, !series.isEmpty else { return [] }

        var contributors: [Contributor] = []
        var rest: [SeriesStorage] = []

        for item in series {
            let share = Double(item.bytes) / Double(total)
            if contributors.count < Layout.maxContributors, share >= Layout.donutMinimumShare {
                contributors.append(
                    Contributor(
                        id: "\(item.id.rawValue)", title: item.title, bytes: item.bytes,
                        color: color(for: item.title), members: [item]))
            } else {
                rest.append(item)
            }
        }

        let restBytes = rest.reduce(0) { $0 + $1.bytes }
        if restBytes > 0 {
            contributors.append(
                Contributor(
                    id: "other", title: "Other", bytes: restBytes, color: Palette.muted,
                    members: rest))
        }

        return contributors
    }

    fileprivate static func color(for title: String) -> Color {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in title.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        let hue = Double(hash % 360) / 360
        return Color(hue: hue, saturation: 0.55, brightness: 0.75)
    }

    fileprivate func SmallContributors(_ contributors: [Contributor]) -> some View {
        let selected = contributors.first { $0.id == selectedContributor }

        return VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text("Storage Breakdown")
                    .font(.title3)
                    .fontWeight(.bold)

                Text("Share of downloaded storage by series")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .center, spacing: dimensions.spacing.space16) {
                Donut(contributors)
                    .frame(width: Layout.donutSize, height: Layout.donutSize)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                        if let selected {
                            ForEach(selected.members) { member in
                                LegendRow(
                                    title: member.title, bytes: member.bytes, color: selected.color
                                ) { selectedContributor = nil }
                            }
                        } else {
                            ForEach(contributors) { item in
                                LegendRow(title: item.title, bytes: item.bytes, color: item.color) {
                                    selectedContributor = item.id
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: Layout.legendHeight, alignment: .top)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.85),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top, endPoint: .bottom)
                )
            }
        }
        .animation(.settle, value: selectedContributor)
        .sensoryFeedback(.selection, trigger: selectedContributor)
    }

    fileprivate func Donut(_ contributors: [Contributor]) -> some View {
        ZStack {
            Chart(contributors) { item in
                SectorMark(
                    angle: .value("Size", item.bytes),
                    innerRadius: .ratio(Layout.donutTrackInner),
                    outerRadius: .ratio(Layout.donutTrackOuter),
                    angularInset: Layout.donutTrackInset
                )
                .foregroundStyle(
                    item.color.opacity(selectedContributor == item.id ? 0 : Layout.donutTrackOpacity)
                )
                .cornerRadius(Layout.donutTrackCornerRadius)
            }
            .chartLegend(.hidden)

            Chart(contributors) { item in
                let isSelected = selectedContributor == item.id
                SectorMark(
                    angle: .value("Size", item.bytes),
                    innerRadius: .ratio(
                        isSelected ? Layout.donutValueInnerSelected : Layout.donutValueInnerUnselected),
                    outerRadius: .ratio(
                        isSelected ? Layout.donutValueOuterSelected : Layout.donutValueOuterUnselected),
                    angularInset: Layout.donutValueInset
                )
                .foregroundStyle(item.color)
                .cornerRadius(Layout.donutValueCornerRadius)
            }
            .chartLegend(.hidden)
        }
        .contentShape(Rectangle())
        .animation(.spring(duration: 0.3), value: selectedContributor)
        .onTapGesture { location in
            handleTap(at: location, in: CGSize(width: Layout.donutSize, height: Layout.donutSize),
                contributors: contributors)
        }
    }

    private func handleTap(at location: CGPoint, in size: CGSize, contributors: [Contributor]) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = location.x - center.x
        let dy = location.y - center.y

        var angle = atan2(dy, dx) + .pi / 2
        if angle < 0 { angle += 2 * .pi }
        let degrees = angle * 180 / .pi

        let total = contributors.reduce(0) { $0 + $1.bytes }
        guard total > 0 else { return }

        var current: Double = 0
        for item in contributors {
            let span = Double(item.bytes) / Double(total) * 360
            if degrees >= current && degrees < current + span {
                selectedContributor = selectedContributor == item.id ? nil : item.id
                return
            }
            current += span
        }
    }

    fileprivate func LegendRow(
        title: String, bytes: Int64, color: Color, onTap: @escaping () -> Void
    ) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Circle()
                .fill(color)
                .frame(width: Layout.legendDot, height: Layout.legendDot)

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .tappable(action: onTap)
    }

    fileprivate func Row(_ item: SeriesStorage, total: Int64) -> some View {
        let percent = total > 0 ? Int((Double(item.bytes) / Double(total) * 100).rounded()) : 0

        return NavigationLink {
            DetailsScreen(entry: .library(item.id))
                .navigationTransition(
                    .zoom(sourceID: "storage-\(item.id)", in: zoom))
        } label: {
            SeriesCard(
                title: item.title, cover: item.cover, authors: item.authors,
                sources: item.sources,
                zoom: ZoomSource(id: "storage-\(item.id)", namespace: zoom)
            ) {
                StorageFooter(item, percent: percent)
            }
        }
        .buttonStyle(.plain)
        .overlayPreferenceValue(BinSlot.self) { slot in
            GeometryReader { proxy in
                if let slot {
                    let rect = proxy[slot]
                    Image(systemName: "trash")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.dangerText)
                        .frame(width: rect.width, height: rect.height)
                        .background(.dangerSubtle, in: .circle)
                        .overlay { Circle().strokeBorder(.dangerBorder) }
                        .frame(width: dimensions.size.icon32, height: dimensions.size.icon32)
                        .contentShape(.rect)
                        .tappable { deletingSeries = item }
                        .accessibilityLabel("Delete downloaded chapters")
                        .position(x: rect.midX, y: rect.midY)
                }
            }
        }
    }

    fileprivate func StorageFooter(_ item: SeriesStorage, percent: Int) -> some View {
        let held = item.downloaded.filter { $0 }.count

        return VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space4) {
                Text(ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file))
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(Palette.Tone.success.text)
                    .padding(.horizontal, dimensions.spacing.space8)
                    .padding(.vertical, dimensions.spacing.space2)
                    .background(Palette.Tone.success.subtle, in: .capsule)

                Spacer(minLength: dimensions.spacing.space4)

                Text("\(percent)% of total")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)

                Color.clear
                    .frame(width: dimensions.size.icon24, height: dimensions.size.icon24)
                    .anchorPreference(key: BinSlot.self, value: .bounds) { $0 }
            }

            if !item.downloaded.isEmpty {
                HStack(spacing: dimensions.spacing.space8) {
                    Strip(item.downloaded)

                    Text("\(held) of \(item.downloaded.count)")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    fileprivate func Strip(_ downloaded: [Bool]) -> some View {
        Canvas { context, size in
            let track = Capsule().path(in: CGRect(origin: .zero, size: size))
            context.fill(track, with: .style(.quaternary))
            context.clip(to: track)

            let slot = size.width / CGFloat(downloaded.count)
            var start: Int?
            for index in 0...downloaded.count {
                let held = index < downloaded.count && downloaded[index]
                if held, start == nil {
                    start = index
                } else if !held, let first = start {
                    let rect = CGRect(
                        x: CGFloat(first) * slot, y: 0,
                        width: max(CGFloat(index - first) * slot, Layout.minRun),
                        height: size.height)
                    context.fill(Path(rect), with: .color(Palette.Tone.success.text))
                    start = nil
                }
            }
        }
        .frame(height: Layout.stripHeight)
        .accessibilityHidden(true)
    }

    fileprivate var Skeleton: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                RoundedRectangle(cornerRadius: dimensions.radius.radius12)
                    .fill(.primary.opacity(Layout.skeletonFillOpacity))
                    .frame(height: Layout.coverHeight)
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BinSlot: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - Contributor

extension DownloadStorageSection {
    fileprivate struct Contributor: Identifiable {
        let id: String
        let title: String
        let bytes: Int64
        let color: Color
        let members: [SeriesStorage]
    }
}
