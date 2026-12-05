//
//  SourcePresetRow.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct SourcePresetRow: View {
    let source: Source
    let preset: SourcePreset
    let onOpen: () -> Void
    let onOpenSeries: (SeriesStub) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.compositor) private var compositor
    @State private var vm: SourcePresetViewModel?

    init(
        source: Source,
        preset: SourcePreset,
        vm: SourcePresetViewModel? = nil,
        onOpen: @escaping () -> Void,
        onOpenSeries: @escaping (SeriesStub) -> Void
    ) {
        self.source = source
        self.preset = preset
        self.onOpen = onOpen
        self.onOpenSeries = onOpenSeries
        _vm = State(initialValue: vm)
    }

    private enum Layout {
        static let skeletonCount = 6
        static let carouselVisible = 3
        static let unavailableHeight: CGFloat = 160
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            Header
            Content
        }
        .padding(dimensions.spacing.space16)
        .background(.surface)
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12))
        .task {
            guard vm == nil else {
                vm?.resume()
                return
            }
            let model = SourcePresetViewModel(
                source: source, preset: preset, database: compositor.database)
            vm = model
            await model.load()
        }
        .onDisappear { vm?.stop() }
    }

    private func shown(_ subtitle: String) -> String {
        #if DEBUG
            if DemoSources.shared != nil,
                let stem = source.descriptor.slug.split(separator: ".").last
            {
                return subtitle.replacingOccurrences(
                    of: String(stem), with: source.descriptor.name, options: .caseInsensitive)
            }
        #endif

        return subtitle
    }

    private var Header: some View {
        HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space8) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(preset.name)
                    .font(.title2)
                    .fontWeight(.bold)

                if let subtitle = preset.subtitle {
                    Text(shown(subtitle))
                        .font(.footnote)
                        .foregroundStyle(.muted)
                }
            }

            Spacer()

            Image(systemName: "chevron.forward")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.muted)
        }
        .contentShape(.rect)
        .tappable(action: onOpen)
    }

    private var phase: LoadPhase {
        switch vm?.phase {
        case nil, .loading: .pending
        case .loaded(let items) where items.isEmpty: .empty
        case .loaded: .content
        case .failed: .failed
        }
    }

    @ViewBuilder
    private var Content: some View {
        Group {
            switch phase {
            case .pending:
                Skeleton
            case .empty:
                Unavailable {
                    UnavailableView("No Results", systemImage: "magnifyingglass") {
                        Text("\(source.descriptor.name) didn't return anything for this.")
                    } actions: {
                        Button("Try Again") { Task { await vm?.load() } }
                    }
                }
            case .content:
                if case .loaded(let items) = vm?.phase {
                    Carousel(items)
                }
            case .failed:
                if case .failed(let failure) = vm?.phase {
                    Unavailable {
                        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
                            Text(failure.message)
                        } actions: {
                            if failure.isRetryable {
                                Button("Try Again") { Task { await vm?.load() } }
                            }
                        }
                    }
                }
            }
        }
        .transition(.opacity)
        .animation(.settle, value: phase)
    }

    private var Skeleton: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: dimensions.spacing.space12) {
                ForEach(0..<Layout.skeletonCount, id: \.self) { _ in
                    SourceCard()
                        .containerRelativeFrame(
                            .horizontal,
                            count: Layout.carouselVisible,
                            spacing: dimensions.spacing.space12
                        )
                }
            }
        }
        .scrollDisabled(true)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func Carousel(_ items: [SeriesStub]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: dimensions.spacing.space12) {
                ForEach(items, id: \.slug) { stub in
                    SourceCard(
                        stub: stub, source: source, match: vm?.match(for: stub)
                    )
                    .containerRelativeFrame(
                        .horizontal,
                        count: Layout.carouselVisible,
                        spacing: dimensions.spacing.space12
                    )
                    .tappable { onOpenSeries(stub) }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
    }

    private func Unavailable<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity)
            .frame(minHeight: Layout.unavailableHeight)
    }
}
