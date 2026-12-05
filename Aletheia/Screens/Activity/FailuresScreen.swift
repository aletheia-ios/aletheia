//
//  FailuresScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import SwiftUI
import Tagged

struct FailuresScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var vm: FailuresViewModel?
    @Namespace private var zoom

    @State private var detailsOpens = 0
    private var grouping: FailuresViewModel.Grouping { vm?.grouping ?? .source }

    private enum Layout {
        static let fillOpacity = 0.05
        static let iconSize: CGFloat = 36
        static let headerIconSize: CGFloat = 24
        static let coverAspect: CGFloat = 11 / 16
        static let coverWidth: CGFloat = 96
        static let headerCoverHeight: CGFloat = 24
        static let coverTarget = CGSize(width: coverWidth, height: coverWidth / coverAspect)
        static let headerCoverTarget = CGSize(
            width: headerCoverHeight * coverAspect, height: headerCoverHeight)
        static let swap: Animation = .smooth(duration: 0.3)
        static let skeletonCards = 4
        static let skeletonTitle: CGFloat = 16
        static let skeletonCaption: CGFloat = 12
        static let skeletonRetry: CGFloat = 24
        static let skeletonHeaderWidth: CGFloat = 120
        static let skeletonCountWidth: CGFloat = 56
        static let skeletonTitleWidth: CGFloat = 152
        static let skeletonReasonWidth: CGFloat = 200
        static let skeletonDateWidth: CGFloat = 96
        static let skeletonRetryWidth: CGFloat = 76
    }

    private var phase: LoadPhase {
        if let vm {
            if vm.failure != nil {
                .failed
            } else if vm.entries == nil {
                .pending
            } else if vm.isEmpty {
                .empty
            } else {
                .content
            }
        } else {
            .pending
        }
    }

    var body: some View {
        ZStack {
            switch phase {
            case .content:
                if let vm { List(vm).transition(.opacity) }
            case .empty:
                Recovered.transition(.opacity)
            case .failed:
                if let vm, let failure = vm.failure {
                    Unavailable(failure).transition(.opacity)
                }
            default:
                Skeleton.transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .navigationTitle("Failures")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard vm == nil else { return }
            let model = FailuresViewModel(
                database: compositor.database,
                registry: compositor.registry,
                refresher: compositor.refresh,
                trackers: compositor.trackers
            )
            vm = model
            model.observe()
        }
    }
}

// MARK: - Content

extension FailuresScreen {
    fileprivate func List(_ vm: FailuresViewModel) -> some View {
        VStack(spacing: 0) {
            if (vm.entries?.count ?? 0) > 1 {
                GroupingControl
                    .transition(cardTransition)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(vm.sections) { section in
                        Section {
                            ForEach(section.entries) { entry in
                                Row(entry, marker: section.markers[entry.id], vm: vm)
                                    .padding(.top, dimensions.spacing.space12)
                                    .transition(cardTransition)
                            }
                        } header: {
                            Header(section, vm: vm)
                                .padding(
                                    .top,
                                    section.id == vm.sections.first?.id
                                        ? 0 : dimensions.spacing.space24
                                )
                                .transition(cardTransition)
                        }
                    }

                    if let links = vm.links, !links.isEmpty {
                        Section {
                            ForEach(links) { entry in
                                TrackingRow(entry, vm: vm)
                                    .padding(.top, dimensions.spacing.space12)
                                    .transition(cardTransition)
                            }
                        } header: {
                            TrackingHeader(links.count)
                                .padding(.top, vm.sections.isEmpty ? 0 : dimensions.spacing.space24)
                                .transition(cardTransition)
                        }
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space16)
            }
        }
        .animation(Layout.swap, value: grouping)
        .animation(Layout.swap, value: vm.entries)
        .animation(Layout.swap, value: vm.links)
        .animation(Layout.swap, value: vm.retrying)
    }

    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    fileprivate var Skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                HStack(spacing: dimensions.spacing.space8) {
                    RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                        .fill(.primary.opacity(Layout.fillOpacity))
                        .frame(width: Layout.headerIconSize, height: Layout.headerIconSize)

                    Bar(Layout.skeletonHeaderWidth, Layout.skeletonTitle)

                    Spacer(minLength: 0)

                    Bar(Layout.skeletonCountWidth, Layout.skeletonCaption)
                }
                .frame(minHeight: dimensions.touchTarget)

                ForEach(0..<Layout.skeletonCards, id: \.self) { _ in
                    SkeletonCard
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
            .shimmer()
        }
        .scrollDisabled(true)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    fileprivate var SkeletonCard: some View {
        HStack(spacing: 0) {
            Color.primary.opacity(Layout.fillOpacity)
                .frame(width: Layout.coverWidth)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Bar(Layout.skeletonTitleWidth, Layout.skeletonTitle)

                Bar(Layout.skeletonReasonWidth, Layout.skeletonCaption)

                HStack {
                    Bar(Layout.skeletonDateWidth, Layout.skeletonCaption)

                    Spacer(minLength: 0)

                    Bar(Layout.skeletonRetryWidth, Layout.skeletonRetry)
                }
            }
            .padding(dimensions.spacing.space12)
        }
        .background(Palette.surface)
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }

    fileprivate func Bar(_ width: CGFloat, _ height: CGFloat) -> some View {
        Capsule()
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(width: width, height: height)
    }

    fileprivate var GroupingControl: some View {
        Picker("Group by", selection: Binding(get: { grouping }, set: { vm?.grouping = $0 })) {
            ForEach(FailuresViewModel.Grouping.allCases) { option in
                Text(option.label).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.vertical, dimensions.spacing.space8)
    }

    @ViewBuilder
    fileprivate func Header(_ section: FailuresViewModel.Section, vm: FailuresViewModel)
        -> some View
    {
        if grouping == .series, let entry = section.entries.first {
            NavigationLink {
                DetailsScreen(entry: .library(SeriesRecord.ID(rawValue: entry.seriesId)))
                    .navigationTransition(
                        .zoom(sourceID: "failures-header-\(entry.seriesId)", in: zoom))
            } label: {
                HeaderContent(section, vm: vm)
                    .contentShape(.rect)
                    .matchedTransitionSource(
                        id: "failures-header-\(entry.seriesId)", in: zoom)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
            .accessibilityHint("Opens the series")
        } else {
            HeaderContent(section, vm: vm)
        }
    }

    fileprivate func HeaderContent(_ section: FailuresViewModel.Section, vm: FailuresViewModel)
        -> some View
    {
        HStack(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                if let slug = section.sourceSlug {
                    if let icon = compositor.registry.source(slug: slug)?.descriptor.icon {
                        SourceIcon(icon, size: Layout.headerIconSize)
                    }
                } else if let entry = section.entries.first {
                    HeaderCover(entry)
                }

                Text(section.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Count(section)
            }
            .accessibilityElement(children: .combine)

            if section.count > 1 {
                RetryAllButton(section, vm: vm)
            }

            if grouping == .series {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(minHeight: dimensions.touchTarget)
    }

    fileprivate func RetryAllButton(_ section: FailuresViewModel.Section, vm: FailuresViewModel)
        -> some View
    {
        let retrying = section.entries.contains { vm.retrying.contains($0.id) }

        return Text("Retry All")
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(.brand)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space4)
            .background(.brand.opacity(0.1), in: .capsule)
            .tappable { Task { await vm.retryAll(section.entries) } }
            .accessibilityLabel("Retry all \(section.count) failures")
            .opacity(retrying ? 0 : 1)
            .allowsHitTesting(!retrying)
            .overlay(alignment: .trailing) { RetrySpinner(retrying) }
    }

    @ViewBuilder
    fileprivate func RetrySpinner(_ retrying: Bool) -> some View {
        if retrying {
            Spinner()
                .font(.footnote)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    fileprivate func Count(_ section: FailuresViewModel.Section) -> some View {
        if grouping == .source {
            Text("^[\(section.count) series](inflect: true)")
                .font(.caption)
                .foregroundStyle(.muted)
                .contentTransition(.numericText(value: Double(section.count)))
        } else {
            Text("^[\(section.count) source](inflect: true)")
                .font(.caption)
                .foregroundStyle(.muted)
                .contentTransition(.numericText(value: Double(section.count)))
        }
    }

    @ViewBuilder
    fileprivate func Row(_ entry: FailuresViewModel.Entry, marker: String?, vm: FailuresViewModel)
        -> some View
    {
        if grouping == .source {
            NavigationLink {
                DetailsScreen(entry: .library(SeriesRecord.ID(rawValue: entry.seriesId)))
                    .navigationTransition(
                        .zoom(sourceID: "failures-row-\(entry.id)", in: zoom))
            } label: {
                RowCard(entry, marker: marker, vm: vm)
                    .contentShape(.rect)
                    .matchedTransitionSource(id: "failures-row-\(entry.id)", in: zoom)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
        } else {
            RowCard(entry, marker: marker, vm: vm)
        }
    }

    fileprivate func RowCard(
        _ entry: FailuresViewModel.Entry, marker: String?, vm: FailuresViewModel
    )
        -> some View
    {
        HStack(spacing: 0) {
            if grouping == .source {
                Cover(entry)
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space12) {
                    if grouping == .series {
                        Icon(entry)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space4) {
                        Text(grouping == .source ? entry.title : entry.sourceName)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if let marker {
                            Text(marker)
                                .font(.caption)
                                .foregroundStyle(.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if grouping == .source {
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                Text(entry.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack {
                    HStack(spacing: dimensions.spacing.space4) {
                        Text("Last tried")
                        LiveRelativeText(date: entry.attemptedDate)
                    }
                    .font(.caption2)
                    .foregroundStyle(.muted)

                    Spacer(minLength: 0)

                    Retry(entry, vm: vm)
                }
            }
            .padding(dimensions.spacing.space12)
        }
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .glassEffect(
            grouping == .source ? .regular.interactive() : .regular,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    fileprivate func Cover(_ entry: FailuresViewModel.Entry) -> some View {
        let local = compositor.assets.local(for: entry.path)

        return Color.clear
            .frame(width: Layout.coverWidth)
            .frame(maxHeight: .infinity)
            .overlay {
                CoverImage(
                    url: local ?? entry.cover, slug: entry.sourceSlug,
                    decode: .fit(Layout.coverTarget))
            }
            .clipped()
    }

    fileprivate func HeaderCover(_ entry: FailuresViewModel.Entry) -> some View {
        let local = compositor.assets.local(for: entry.path)

        return Color.clear
            .aspectRatio(Layout.coverAspect, contentMode: .fit)
            .frame(height: Layout.headerCoverHeight)
            .overlay {
                CoverImage(
                    url: local ?? entry.cover, slug: entry.sourceSlug,
                    decode: .fit(Layout.headerCoverTarget))
            }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
    }

    @ViewBuilder
    fileprivate func Icon(_ entry: FailuresViewModel.Entry) -> some View {
        if let icon = compositor.registry.source(slug: entry.sourceSlug)?.descriptor.icon {
            SourceIcon(
                icon, size: Layout.iconSize, cornerRadius: dimensions.radius.radius8)
        } else {
            Image(systemName: "questionmark")
                .font(.footnote)
                .foregroundStyle(.muted)
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .background(
                    .primary.opacity(Layout.fillOpacity),
                    in: .rect(cornerRadius: dimensions.radius.radius8))
        }
    }

    fileprivate func Retry(_ entry: FailuresViewModel.Entry, vm: FailuresViewModel) -> some View {
        let retrying = vm.retrying.contains(entry.id)

        return Text("Try Again")
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(.brand)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space4)
            .background(.brand.opacity(0.1), in: .capsule)
            .tappable { Task { await vm.retry(entry) } }
            .opacity(retrying ? 0 : 1)
            .allowsHitTesting(!retrying)
            .overlay(alignment: .trailing) { RetrySpinner(retrying) }
    }

    fileprivate var Recovered: some View {
        UnavailableView("Everything's Working", systemImage: "checkmark.circle") {
            Text("Sources and trackers are all fine.")
        }
    }

    // MARK: Tracking

    fileprivate func TrackingHeader(_ count: Int) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "app.connected.to.app.below.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: Layout.headerIconSize)

            Text("Tracking")
                .font(.subheadline)
                .fontWeight(.semibold)

            Spacer(minLength: 0)

            Text("^[\(count) series](inflect: true)")
                .font(.caption)
                .foregroundStyle(.muted)
                .contentTransition(.numericText(value: Double(count)))
        }
        .frame(minHeight: dimensions.touchTarget)
        .accessibilityElement(children: .combine)
    }

    fileprivate func TrackingRow(_ entry: FailuresViewModel.TrackerEntry, vm: FailuresViewModel)
        -> some View
    {
        HStack(spacing: 0) {
            NavigationLink {
                DetailsScreen(entry: .library(SeriesRecord.ID(rawValue: entry.seriesId)))
                    .navigationTransition(
                        .zoom(sourceID: "failures-tracker-\(entry.seriesId)", in: zoom))
            } label: {
                TrackingCover(entry)
                    .matchedTransitionSource(
                        id: "failures-tracker-\(entry.seriesId)", in: zoom)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space12) {
                    Image(entry.tracker.icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Layout.iconSize, height: Layout.iconSize)
                        .clipShape(.rect(cornerRadius: dimensions.radius.radius8))

                    VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                        Text(entry.title)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if entry.remoteTitle != entry.title, !entry.remoteTitle.isEmpty {
                            Text("Linked to \(entry.remoteTitle)")
                                .font(.caption2)
                                .foregroundStyle(.muted)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Text(entry.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack {
                    if let attempted = entry.attemptedDate.known {
                        HStack(spacing: dimensions.spacing.space4) {
                            Text("Last tried")
                            LiveRelativeText(date: attempted)
                        }
                        .font(.caption2)
                        .foregroundStyle(.muted)
                    }

                    Spacer(minLength: 0)

                    if !entry.isWaiting {
                        TrackingRetry(entry, vm: vm)
                    }
                }
            }
            .padding(dimensions.spacing.space12)
        }
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
    }

    fileprivate func TrackingCover(_ entry: FailuresViewModel.TrackerEntry) -> some View {
        let local = compositor.assets.local(for: entry.path)

        return Color.clear
            .frame(width: Layout.coverWidth)
            .frame(maxHeight: .infinity)
            .overlay {
                CoverImage(url: local ?? entry.cover, decode: .fit(Layout.coverTarget))
            }
            .clipped()
    }

    fileprivate func TrackingRetry(_ entry: FailuresViewModel.TrackerEntry, vm: FailuresViewModel)
        -> some View
    {
        Text("Try Again")
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(.brand)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space4)
            .background(.brand.opacity(0.1), in: .capsule)
            .tappable { vm.retry(entry) }
    }

    fileprivate func Unavailable(_ failure: Failure) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
            Text(failure.message)
        }
    }
}
