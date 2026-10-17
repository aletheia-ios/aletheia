//
//  SearchScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct SearchScreen: View {
    var reset: Int = 0
    var source: Source? = nil
    var query: String = ""
    var preset: SourcePreset? = nil
    var embedded: Bool = false

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var vm = SearchViewModel()
    @State private var seriesRoute: SeriesRoute?
    @State private var gridRoute: GridRoute?
    @State private var gvm: SearchGridViewModel?
    @State private var observing = false
    @State private var showingRefine = false
    @State private var showingSettings = false
    @State private var gridScroll = GridScrollPhase()
    @State private var recents: [String] = []

    private enum Layout {
        static let skeletonCount = 6
        static let carouselVisible = 3
        static let unavailableHeight: CGFloat = 160
        static let heroIcon: CGFloat = 80
        static let heroLift: CGFloat = 24
    }

    private struct SeriesRoute: Identifiable, Hashable {
        let sourceSlug: String
        let stub: SeriesStub

        var id: String { "\(sourceSlug)/\(stub.slug)" }
    }

    private struct GridRoute: Identifiable, Hashable {
        let sourceSlug: String
        let query: String

        var id: String { sourceSlug }
    }

    var body: some View {
        if let source {
            Focused(source)
        } else {
            Global
        }
    }

    @ViewBuilder
    private var Global: some View {
        @Bindable var vm = vm

        if embedded {
            GlobalContent
                .searchable(
                    text: $vm.query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search every source")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .navigationTitle(query)
                .navigationBarTitleDisplayMode(.inline)
                .modifier(GlobalLifecycle(vm: vm, seed: query, compositor: compositor))
        } else {
            NavigationStack {
                GlobalContent
                    .navigationTitle("Search")
                    .toolbarTitleDisplayMode(.large)
                    .wallpaper()
            }
            .searchable(
                text: $vm.query, placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search every source")
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .modifier(GlobalLifecycle(vm: vm, seed: query, compositor: compositor))
            .onChange(of: reset) {
                if seriesRoute != nil || gridRoute != nil {
                    seriesRoute = nil
                    gridRoute = nil
                } else {
                    vm.query = ""
                }
            }
        }
    }

    private var GlobalContent: some View {
        @Bindable var vm = vm

        return ScrollView {
            VStack(spacing: dimensions.spacing.space12) {
                if !vm.active {
                    Hero
                        .padding(.top, Layout.heroLift)
                        .transition(.replace(reduceMotion: reduceMotion).combined(with: .opacity))
                }

                AdultControls
                    .padding(.horizontal, dimensions.screenMargin)

                Group {
                    if vm.noSources {
                        ContentUnavailableView {
                            Label("No Sources in Search", systemImage: "puzzlepiece")
                        } description: {
                            Text("Switch on a source in Search Settings to see its results here.")
                        } actions: {
                            Button("Choose Sources") { showingSettings = true }
                                .buttonStyle(.glassProminent)
                        }
                        .padding(.top, dimensions.spacing.space48)
                        .transition(.replace(reduceMotion: reduceMotion))
                    } else if vm.active, vm.allEmpty {
                        ContentUnavailableView.search(text: vm.submitted)
                            .padding(.top, dimensions.spacing.space48)
                            .transition(.replace(reduceMotion: reduceMotion))
                    } else if !vm.active {
                        Recents
                            .padding(.horizontal, dimensions.screenMargin)
                            .transition(.replace(reduceMotion: reduceMotion))
                    } else {
                        Sections
                            .padding(.horizontal, dimensions.screenMargin)
                            .transition(.replace(reduceMotion: reduceMotion))
                    }
                }
                .animation(.settle, value: vm.stateKey)
            }
            .padding(.bottom, dimensions.screenMargin)
            .frame(maxWidth: .infinity)
            .animation(.smooth(duration: 0.4), value: vm.active)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(.canvas)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Image(systemName: "gearshape")
                    .tappable { showingSettings = true }
            }
        }
        .task(id: vm.active) { recents = RecentSearches.entries }
        .onChange(of: showingSettings) { recents = RecentSearches.entries }
        .navigationDestination(item: $seriesRoute) { route in
            DetailsScreen(entry: .source(sourceSlug: route.sourceSlug, stub: route.stub))
        }
        .navigationDestination(item: $gridRoute) { route in
            if let source = compositor.registry.source(slug: route.sourceSlug) {
                SearchScreen(source: source, query: route.query)
            }
        }
        .navigationDestination(isPresented: $showingSettings) { SearchSettingsScreen() }
    }

    private struct GlobalLifecycle: ViewModifier {
        let vm: SearchViewModel
        let seed: String
        let compositor: Compositor

        func body(content: Content) -> some View {
            content
                .task {
                    vm.configure(
                        sources: compositor.registry.sources, database: compositor.database)
                    Signposts.end(.searchReady)
                    guard !seed.isEmpty, vm.query.isEmpty, vm.submitted.isEmpty else { return }
                    vm.query = seed
                }
                .onAppear { vm.resume() }
                .onDisappear { vm.stop() }

        }
    }

    // MARK: Adult sources

    @ViewBuilder
    private var AdultControls: some View {
        if vm.active, vm.hiddenAdultCount > 0 {
            HStack(spacing: dimensions.spacing.space8) {
                Spacer()

                Text("^[\(vm.hiddenAdultCount) adult source](inflect: true) hidden")
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
            .animation(.smooth(duration: 0.25), value: vm.hiddenAdultCount)
        }
    }

    private func Focused(_ source: Source) -> some View {
        Group {
            if let gvm {
                FocusedContent(source: source, gvm: gvm)
            } else {
                Color.canvas
            }
        }
        .task {
            guard gvm == nil else { return }
            if let preset {
                gvm = SearchGridViewModel(
                    source: source, preset: preset, database: compositor.database)
            } else {
                gvm = SearchGridViewModel(
                    source: source, query: query, database: compositor.database)
            }
            await gvm?.loadFilters()
        }
    }

    @ViewBuilder
    private func FocusedContent(source: Source, gvm: SearchGridViewModel) -> some View {
        @Bindable var gvm = gvm

        Group {
            if gvm.supportsSearch {
                FocusedResults(source: source, gvm: gvm)
                    .searchable(
                        text: $gvm.searchText,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search \(source.descriptor.name)")
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            } else {
                FocusedResults(source: source, gvm: gvm)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .background(.canvas)
        .navigationTitle(preset?.name ?? source.descriptor.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $seriesRoute) { route in
            DetailsScreen(entry: .source(sourceSlug: route.sourceSlug, stub: route.stub))
        }
        .sheet(isPresented: $showingRefine) {
            SearchRefineSheet(vm: gvm)
        }
        .onAppear {
            guard !observing else { return }
            observing = true
            gvm.startObserving()
        }
        .onDisappear {
            gvm.stopObserving()
            observing = false
        }
    }

    private func FocusedResults(source: Source, gvm: SearchGridViewModel) -> some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space12) {
                SearchGridControls(vm: gvm) { showingRefine = true }

                SearchResultsGrid(vm: gvm) { stub in
                    seriesRoute = SeriesRoute(sourceSlug: source.descriptor.slug, stub: stub)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space8)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.top, for: .sizeChanges)
        .onScrollGeometryChange(for: GridScroll.self) { geometry in
            GridScroll(
                offset: Int(geometry.contentOffset.y.rounded()),
                content: Int(geometry.contentSize.height.rounded()),
                viewport: Int(geometry.containerSize.height.rounded()))
        } action: { old, new in
            let slug = source.descriptor.slug
            if old.content != new.content {
                AppLog.shared.log(
                    "grid content for '\(slug)' \(old.content) -> \(new.content), offset \(old.offset) -> \(new.offset)",
                    category: .search)
            }
            if abs(new.offset - old.offset) > new.viewport {
                AppLog.shared.log(
                    "grid offset jumped for '\(slug)' \(old.offset) -> \(new.offset)",
                    category: .search)
            } else if gridScroll.phase == .idle || gridScroll.phase == .animating,
                old.content == new.content, old.offset != new.offset,
                new.content > new.viewport
            {
                AppLog.shared.log(
                    "grid offset moved without a finger for '\(slug)' \(old.offset) -> \(new.offset), phase \(gridScroll.phase)",
                    category: .search)
            }
        }
        .onScrollPhaseChange { _, phase in
            gridScroll.phase = phase
        }
    }

    private var Hero: some View {
        VStack(spacing: dimensions.spacing.space16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: dimensions.size.icon32))
                .foregroundStyle(.brand)
                .frame(width: Layout.heroIcon, height: Layout.heroIcon)
                .glassEffect(.regular, in: .circle)

            Text("Find series across every source.")
                .font(.footnote)
                .foregroundStyle(.muted)
        }
        .padding(.bottom, Layout.heroLift)
    }

    // MARK: Recents

    @ViewBuilder
    private var Recents: some View {
        if !recents.isEmpty {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader(title: "Recent") {
                    Button("Clear") {
                        RecentSearches.clear()
                        recents = []
                    }
                    .font(.subheadline)
                    .foregroundStyle(.muted)
                }

                VStack(spacing: dimensions.spacing.space8) {
                    ForEach(recents, id: \.self) { entry in
                        RecentRow(entry)
                    }
                }
            }
            .padding(.top, dimensions.spacing.space8)
            .animation(.settle, value: recents)
        }
    }

    private func RecentRow(_ entry: String) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.subheadline)
                .foregroundStyle(.muted)

            Text(entry)
                .font(.subheadline)
                .lineLimit(1)

            Spacer(minLength: 0)

            Image(systemName: "arrow.up.left")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.muted)
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
        .tappable { vm.query = entry }
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive) {
                RecentSearches.remove(entry)
                recents = RecentSearches.entries
            }
        }
    }

    private var Sections: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(vm.sections) { section in
                ResultSection(section)
            }
        }
        .padding(.top, dimensions.spacing.space8)
    }

    private func lockedID(_ section: SearchViewModel.Section) -> SourceRecord.ID? {
        guard let id = vm.lockedSources[section.id], !compositor.privacy.isUnlocked(id) else {
            return nil
        }
        return id
    }

    private func ResultSection(_ section: SearchViewModel.Section) -> some View {
        let locked = lockedID(section)

        return SectionCard {
            SectionHead(section, locked: locked != nil)

            switch section.phase {
            case _ where locked != nil:
                Unavailable {
                    ContentUnavailableView {
                        Label("Locked", systemImage: "faceid")
                    } actions: {
                        Button("Unlock") {
                            guard let locked else { return }
                            Task { _ = await compositor.privacy.unlock(locked) }
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                .transition(.opacity)
            case .searching:
                SkeletonCarousel
            case .failed:
                Unavailable {
                    ContentUnavailableView {
                        Label(
                            section.failure?.title ?? "Couldn't Search",
                            systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(section.failure?.message ?? "")
                    } actions: {
                        if section.failure?.isRetryable == true {
                            Button("Try Again") { vm.retry(section.id) }
                        }
                    }
                }
            case .loaded where section.stubs.isEmpty:
                Unavailable {
                    ContentUnavailableView {
                        Label("No Results", systemImage: "magnifyingglass")
                    } description: {
                        Text("Nothing from \(section.name) matched.")
                    }
                }
            case .loaded:
                Carousel(section)
            }
        }
        .animation(.smooth(duration: 0.35), value: locked)
    }

    private func SectionHead(_ section: SearchViewModel.Section, locked: Bool) -> some View {
        let expandable = !locked && section.phase == .loaded && !section.stubs.isEmpty

        return HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(
                section.source.descriptor.icon, size: dimensions.size.icon32,
                cornerRadius: dimensions.radius.radius8)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(section.name)
                    .font(.title2)
                    .fontWeight(.bold)

                Subtitle(section, locked: locked)
                    .font(.footnote)
                    .foregroundStyle(.muted)
            }

            Spacer()

            if expandable {
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.muted)
            }
        }
        .contentShape(.rect)
        .tappable {
            guard expandable else { return }
            gridRoute = GridRoute(sourceSlug: section.id, query: vm.submitted)
        }
    }

    @ViewBuilder
    private func Subtitle(_ section: SearchViewModel.Section, locked: Bool) -> some View {
        switch section.phase {
        case _ where locked:
            Text("Locked")
        case .searching:
            Text("Searching")
        case .failed:
            Text("Couldn't search")
        case .loaded:
            Text(
                section.hasMore
                    ? "\(SearchViewModel.limit)+ results"
                    : "^[\(section.stubs.count) result](inflect: true)"
            )
        }
    }

    private func Carousel(_ section: SearchViewModel.Section) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: dimensions.spacing.space12) {
                ForEach(section.stubs, id: \.slug) { stub in
                    SourceCard(
                        stub: stub,
                        source: section.source,
                        match: vm.match(in: section.id, for: stub)
                    )
                    .containerRelativeFrame(
                        .horizontal,
                        count: Layout.carouselVisible,
                        spacing: dimensions.spacing.space12
                    )
                    .tappable {
                        seriesRoute = SeriesRoute(sourceSlug: section.id, stub: stub)
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
    }

    private var SkeletonCarousel: some View {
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

    private func Unavailable<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity)
            .frame(minHeight: Layout.unavailableHeight)
    }

    private func SectionCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            content()
        }
        .padding(dimensions.spacing.space16)
        .background(.surface)
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12))
    }
}

private final class GridScrollPhase {
    var phase: ScrollPhase = .idle
}

private struct GridScroll: Equatable {
    let offset: Int
    let content: Int
    let viewport: Int
}
