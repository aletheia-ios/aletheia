//
//  SeriesSearchSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct SeriesSearchSheet: View {
    let query: String

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss
    @State private var vm = SearchViewModel()
    @State private var route: Route?
    @State private var detailsOpens = 0
    @State private var details: [String: SeriesDetail] = [:]
    @State private var refining = false
    @Namespace private var zoom

    private struct Route: Identifiable, Hashable {
        let sourceSlug: String
        let stub: SeriesStub

        var id: String { "\(sourceSlug)/\(stub.slug)" }
    }

    private struct Hit: Identifiable {
        let section: SearchViewModel.Section
        let stub: SeriesStub

        var id: String { "\(section.id)/\(stub.slug)" }
    }

    private enum Layout {
        static let skeletonCount = 3
        static let carouselVisible = 3
        static let unavailableHeight: CGFloat = 240
        static let coverWidth: CGFloat = 120
        static let rowHeight: CGFloat = 120 * 16 / 11
        static let synopsisLines = 4
        static let tagLimit = 2
        static let placeholder = 0.16
    }

    var body: some View {
        let hits = vm.sections.filter { !locked($0) }.flatMap { section in
            section.stubs.map { Hit(section: section, stub: $0) }
        }
        let key = Self.key(query)
        let exact = hits.filter { Self.key($0.stub.title) == key }
        let others = hits.filter { Self.key($0.stub.title) != key }
        let waiting = vm.sections.filter { $0.phase == .searching }.count
        let settled = !vm.sections.isEmpty && waiting == 0

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space32) {
                    if settled, hits.isEmpty {
                        UnavailableView.search(text: query)
                            .frame(maxWidth: .infinity, minHeight: Layout.unavailableHeight)
                    } else {
                        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                            Heading(
                                Text("Exact Matches"),
                                detail: exact.isEmpty
                                    ? nil
                                    : Text("Titled \u{201C}\(query)\u{201D} on ^[\(Set(exact.map(\.section.id)).count) source](inflect: true)"))

                            VStack(spacing: dimensions.spacing.space12) {
                                ForEach(exact) { hit in
                                    Exact(hit)
                                        .transition(.opacity)
                                }
                                if exact.isEmpty, !settled {
                                    ForEach(0..<Layout.skeletonCount, id: \.self) { _ in
                                        ExactSkeleton
                                    }
                                }
                            }
                        }

                        if !others.isEmpty || !settled {
                            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                                Heading(Text("More Results"), detail: nil)

                                ForEach(grouped(others), id: \.0.id) { section, hits in
                                    SourceSection(section, hits: hits)
                                        .transition(.opacity)
                                }
                                if others.isEmpty {
                                    SkeletonCarousel
                                }
                            }
                        }

                        if waiting > 0 {
                            HStack(spacing: dimensions.spacing.space8) {
                                Spinner()
                                Text("Searching ^[\(waiting) more source](inflect: true)")
                            }
                            .font(.footnote)
                            .foregroundStyle(.muted)
                            .frame(maxWidth: .infinity)
                        }
                    }

                    SearchHandoff(
                        text: query,
                        icon: "magnifyingglass",
                        label: { _ in String(localized: "Refine this search") },
                        onSelect: { _ in refining = true }
                    )
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space16)
                .animation(.settle, value: vm.stateKey)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(.canvas)
            .navigationTitle(query)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
            .navigationDestination(item: $route) { route in
                DetailsScreen(entry: .source(sourceSlug: route.sourceSlug, stub: route.stub))
                    .navigationTransition(.zoom(sourceID: route.id, in: zoom))
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
            .sheet(isPresented: $refining) {
                SearchScreen(query: query, onClose: { refining = false })
                    .presentationDetents([.large])
            }
        }
        .presentationDetents([.large])
        .task {
            vm.configure(sources: compositor.registry.sources, database: compositor.database)
            vm.recents = nil
            vm.query = query
        }
        .onAppear { vm.resume() }
        .onDisappear { vm.stop() }
    }

    private func locked(_ section: SearchViewModel.Section) -> Bool {
        guard let id = vm.lockedSources[section.id] else { return false }
        return !compositor.privacy.isUnlocked(id)
    }

    private static func key(_ title: String) -> String {
        String(
            title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }

    private func grouped(_ hits: [Hit]) -> [(SearchViewModel.Section, [Hit])] {
        vm.sections.compactMap { section in
            let mine = hits.filter { $0.section.id == section.id }
            return mine.isEmpty ? nil : (section, mine)
        }
    }

    private func inLibrary(_ hit: Hit) -> Bool {
        if case .inLibrary = vm.match(in: hit.section.id, for: hit.stub)?.outcome { true } else { false }
    }

    private func Heading(_ title: Text, detail: Text?) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            title
                .font(.title3)
                .fontWeight(.bold)
            if let detail {
                detail
                    .font(.footnote)
                    .foregroundStyle(.muted)
            }
        }
    }

    private func Exact(_ hit: Hit) -> some View {
        let source = hit.section.source
        let detail = details[hit.id]
        let owned = inLibrary(hit)

        return HStack(spacing: 0) {
            CoverImage(
                url: hit.stub.cover, referer: source.descriptor.referer,
                slug: source.descriptor.slug,
                downsampleSize: CGSize(width: Layout.coverWidth, height: Layout.rowHeight)
            )
            .frame(width: Layout.coverWidth)
            .frame(maxHeight: .infinity)
            .clipped()
            .overlay {
                if owned {
                    CoverMarker(font: .headline)
                }
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(hit.stub.title)
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .lineLimit(2)
                    .padding(.trailing, dimensions.size.icon24 + dimensions.spacing.space12)

                if let authors = detail?.authors, !authors.isEmpty {
                    Text(authors.joined(separator: ", "))
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(.muted)
                        .lineLimit(1)
                }

                if let synopsis = detail?.synopsis, !synopsis.isEmpty {
                    Text(synopsis.toSynopsis(links: false))
                        .font(.caption2)
                        .foregroundStyle(.muted)
                        .lineLimit(Layout.synopsisLines)
                        .padding(.top, dimensions.spacing.space12)
                }

                Spacer(minLength: dimensions.spacing.space8)

                HStack(spacing: dimensions.spacing.space4) {
                    if let publication = detail?.publication, publication != .Unknown {
                        Badge(text: publication.label, tone: publication.tone, size: .compact)
                    }
                    if owned {
                        Badge("In Library", tone: .success, size: .compact)
                    }
                    TagStrip(tags: detail?.tags ?? [], limit: Layout.tagLimit)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(dimensions.spacing.space12)
        }
        .frame(minHeight: Layout.rowHeight)
        .background(.surface, in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .overlay(alignment: .topTrailing) {
            SourceIcon(source.descriptor.icon, size: dimensions.size.icon24, cornerRadius: dimensions.radius.radius4)
                .padding(dimensions.spacing.space16)
        }
        .contentShape(.rect)
        .matchedTransitionSource(id: hit.id, in: zoom)
        .tappable {
            detailsOpens += 1
            route = Route(sourceSlug: hit.section.id, stub: hit.stub)
        }
        .accessibilityElement(children: .combine)
        .animation(.settle, value: detail == nil)
        .task(id: hit.id) {
            guard details[hit.id] == nil else { return }
            details[hit.id] = try? await source.details(seriesSlug: hit.stub.slug)
        }
    }

    private var ExactSkeleton: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(.primary.opacity(Layout.placeholder))
                .frame(width: Layout.coverWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(verbatim: "Placeholder series title")
                    .font(.headline)
                Text(verbatim: "Author name")
                    .font(.caption)
                Text(verbatim: "A line of synopsis to stand in for the real one")
                    .font(.caption)
            }
            .redacted(reason: .placeholder)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(dimensions.spacing.space12)
        }
        .frame(height: Layout.rowHeight)
        .background(.surface, in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .shimmer()
        .accessibilityHidden(true)
    }

    private func SourceSection(_ section: SearchViewModel.Section, hits: [Hit]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                SourceIcon(
                    section.source.descriptor.icon, size: dimensions.size.icon32,
                    cornerRadius: dimensions.radius.radius8)

                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(section.name)
                        .font(.headline)
                    Text("^[\(hits.count) result](inflect: true)")
                        .font(.footnote)
                        .foregroundStyle(.muted)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: dimensions.spacing.space12) {
                    ForEach(hits) { hit in
                        SourceCard(
                            stub: hit.stub, source: section.source,
                            match: vm.match(in: section.id, for: hit.stub)
                        )
                        .containerRelativeFrame(
                            .horizontal, count: Layout.carouselVisible, spacing: dimensions.spacing.space12)
                        .matchedTransitionSource(id: hit.id, in: zoom)
                        .tappable {
                            detailsOpens += 1
                            route = Route(sourceSlug: section.id, stub: hit.stub)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private var SkeletonCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: dimensions.spacing.space12) {
                ForEach(0..<Layout.carouselVisible, id: \.self) { _ in
                    SourceCard()
                        .containerRelativeFrame(
                            .horizontal, count: Layout.carouselVisible, spacing: dimensions.spacing.space12)
                }
            }
        }
        .scrollDisabled(true)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
