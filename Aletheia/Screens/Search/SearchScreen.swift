//
//  SearchScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI

struct SearchScreen: View {
    var reset: Int = 0
    var source: Source? = nil
    var query: String = ""
    var preset: SourcePreset? = nil
    var onClose: (() -> Void)? = nil

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var vm = SearchViewModel()
    @State private var seriesRoute: SeriesRoute?
    @State private var detailsOpens = 0
    @State private var gridRoute: GridRoute?
    @State private var gvm: SearchGridViewModel?
    @State private var observing = false
    @State private var showingRefine = false
    @State private var showingSettings = false
    @AppStorage(Preferences.Key.searchAdultSources)
    private var adultSources = Preferences.Default.searchAdultSources
    @State private var gridScroll = GridScrollPhase()
    @State private var recents: [String] = []
    @State private var composerHeight: CGFloat = 0
    @State private var scrolled: CGFloat = 0
    @State private var recentsTop: CGFloat = 0
    @State private var cardsTop: CGFloat = 0
    @State private var showingStories = false
    @State private var showingPicks = false
    @FocusState private var composing: Bool

    private enum Layout {
        static let skeletonCount = 6
        static let carouselVisible = 3
        static let unavailableHeight: CGFloat = 160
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

    private var Global: some View {
        NavigationStack {
            GlobalContent
                .navigationTitle("Search")
                .toolbarTitleDisplayMode(.automatic)
                .wallpaper()
        }
        .modifier(GlobalLifecycle(vm: vm, compositor: compositor, query: query))
        .onChange(of: reset) {
            if seriesRoute != nil || gridRoute != nil || showingStories || showingPicks {
                seriesRoute = nil
                gridRoute = nil
                showingStories = false
                showingPicks = false
            } else if vm.query.isEmpty {
                composing = true
            } else {
                vm.query = ""
            }
        }
    }

    private var GlobalContent: some View {
        @Bindable var vm = vm

        return ScrollView {
            VStack(spacing: dimensions.spacing.space12) {
                ComposerSpace(vm.active)

                Group {
                    if vm.noSources {
                        UnavailableView("No Sources in Search", systemImage: "puzzlepiece") {
                            Text("Switch on a source in Search Settings to see its results here.")
                        } actions: {
                            Button("Choose Sources") { showingSettings = true }
                                .buttonStyle(.glassProminent)
                        }
                        .padding(.top, dimensions.spacing.space48)
                        .transition(.replace(reduceMotion: reduceMotion))
                    } else if !vm.active {
                        RecentSearchList(
                            store: .titles, entries: $recents,
                            empty: "Your recent searches are listed here."
                        ) { entry in
                            composing = false
                            vm.query = entry
                        }
                        .onGeometryChange(for: CGFloat.self) {
                            $0.frame(in: .global).minY
                        } action: {
                            recentsTop = $0
                        }
                        .frame(
                            height: max(cardsTop - recentsTop - dimensions.spacing.space12, 0),
                            alignment: .top
                        )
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
        .scrollIndicators(.hidden)
        .scrollDisabled(!vm.active)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .onScrollGeometryChange(for: CGFloat.self) {
            $0.contentOffset.y + $0.contentInsets.top
        } action: {
            scrolled = $1
        }
        .scrollDismissesKeyboard(.immediately)
        .background {
            ZStack(alignment: .bottomTrailing) {
                Color.canvas
                HalftoneMark()
            }
        }
        .safeAreaBar(edge: .bottom) { ComposerSpace(!vm.active) }
        .overlay {
            VStack(spacing: 0) {
                if !vm.active {
                    Spacer(minLength: 0)
                }
                VStack(spacing: dimensions.spacing.space24) {
                    if !vm.active {
                        Shortcuts
                            .transition(.opacity)
                    }
                    Composer
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    composerHeight = $0
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).minY
                } action: {
                    cardsTop = $0
                }
                .offset(y: vm.active ? -scrolled : 0)
                if vm.active {
                    Spacer(minLength: 0)
                }
            }
            .animation(.smooth, value: vm.active)
            .clipped()
        }
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark", action: onClose)
                        .labelStyle(.iconOnly)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Image(systemName: "gearshape")
                    .tappable { showingSettings = true }
            }
        }
        .task(id: vm.active) { recents = RecentSearches.titles.entries }
        .onChange(of: showingSettings) { recents = RecentSearches.titles.entries }
        .onChange(of: adultSources.joinsSearch) { vm.includesAdultSourcesChanged() }
        .navigationDestination(isPresented: $showingStories) { StorySearchScreen() }
        .navigationDestination(isPresented: $showingPicks) { PickedForYouScreen() }
        .navigationDestination(item: $seriesRoute) { route in
            DetailsScreen(entry: .source(sourceSlug: route.sourceSlug, stub: route.stub))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .navigationDestination(item: $gridRoute) { route in
            if let source = compositor.registry.source(slug: route.sourceSlug) {
                SearchScreen(source: source, query: route.query)
            }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SearchSettingsScreen()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close", systemImage: "xmark") { showingSettings = false }
                                .labelStyle(.iconOnly)
                        }
                    }
            }
            .presentationDetents([.large])
        }
    }

    private struct GlobalLifecycle: ViewModifier {
        let vm: SearchViewModel
        let compositor: Compositor
        let query: String

        func body(content: Content) -> some View {
            content
                .task {
                    vm.configure(
                        sources: compositor.registry.sources, database: compositor.database)
                    if !query.isEmpty, vm.query.isEmpty, vm.submitted.isEmpty {
                        vm.query = query
                    }
                    Signposts.end(.searchReady)
                }
                .onAppear { vm.resume() }
                .onDisappear { vm.stop() }

        }
    }

    // MARK: Adult sources

    @ViewBuilder
    private var AdultControls: some View {
        if vm.active, vm.hiddenAdultCount > 0 {
            HStack(spacing: dimensions.spacing.space4) {
                Text("^[\(vm.hiddenAdultCount) adult source](inflect: true) hidden")
                Image(systemName: "chevron.forward")
                    .imageScale(.small)
            }
            .font(.footnote)
            .foregroundStyle(.muted)
            .frame(maxWidth: .infinity, minHeight: dimensions.touchTarget, alignment: .leading)
            .contentShape(.rect)
            .tappable { showingSettings = true }
            .accessibilityHint("Opens Search Settings")
            .padding(.vertical, -dimensions.spacing.space12)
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
                        prompt: "Search \(source.descriptor.name)"
                    )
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
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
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
                    detailsOpens += 1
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

    private var Composer: some View {
        @Bindable var vm = vm

        return SearchComposer(text: $vm.query, prompt: "Find a series", focused: $composing)
            .lapRing(radius: dimensions.radius.radius12, laps: false)
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, vm.active ? dimensions.spacing.space8 : 0)
            .padding(.bottom, vm.active ? 0 : dimensions.spacing.space20)
    }

    private var Shortcuts: some View {
        VStack(spacing: dimensions.spacing.space24) {
            ShortcutCard(
                title: "Picked for You",
                detail: "Insights on your last 7 days of reading and recommended next reads",
                start: 0,
                effect: .sheen
            ) {
                composing = false
                showingPicks = true
            }

            HStack(spacing: dimensions.spacing.space24) {
                ShortcutCard(
                    title: "Search by Image", detail: "Use a panel or screenshot", start: 0)
                ShortcutCard(
                    title: "Search by Story",
                    detail: "Describe what happens",
                    start: 0.5
                ) {
                    composing = false
                    showingStories = true
                }
            }
        }
        .padding(.horizontal, dimensions.screenMargin)
    }

    @ViewBuilder
    private func ComposerSpace(_ shown: Bool) -> some View {
        if shown {
            Color.clear
                .frame(height: composerHeight)
        }
    }

    private var Sections: some View {
        let ranked = (0...2).flatMap { rank in vm.sections.filter { self.rank($0) == rank } }

        return VStack(spacing: dimensions.spacing.space8) {
            AdultControls

            VStack(spacing: dimensions.spacing.space16) {
                ForEach(Array(ranked.enumerated()), id: \.element.id) { index, section in
                    if index > 0 {
                        Divider()
                    }
                    ResultSection(section)
                }
            }
        }
        .animation(.settle, value: ranked.map(\.id))
    }

    private func rank(_ section: SearchViewModel.Section) -> Int {
        if lockedID(section) != nil { return 1 }
        return section.stubs.isEmpty ? 2 : 0
    }

    private func lockedID(_ section: SearchViewModel.Section) -> SourceRecord.ID? {
        guard let id = vm.lockedSources[section.id], !compositor.privacy.isUnlocked(id) else {
            return nil
        }
        return id
    }

    private func ResultSection(_ section: SearchViewModel.Section) -> some View {
        let locked = lockedID(section)

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHead(section, locked: locked)

            if locked == nil {
                switch section.phase {
                case .searching:
                    SkeletonCarousel
                case .failed:
                    Unavailable(
                        section.failure.map { Text($0.title) } ?? Text("Couldn't Search"),
                        icon: "exclamationmark.triangle",
                        description: Text(section.failure?.message ?? ""),
                        retry: section.failure?.isRetryable == true ? section.id : nil)
                case .loaded where section.stubs.isEmpty:
                    Unavailable(
                        Text("No Results"), icon: "magnifyingglass",
                        description: Text("Nothing from \(section.name) matched."),
                        retry: section.id)
                case .loaded:
                    Carousel(section)
                }
            }
        }
        .animation(.smooth(duration: 0.35), value: locked)
        .animation(.settle, value: section.phase)
    }

    private func Unavailable(
        _ title: Text, icon: String, description: Text, retry: String?
    ) -> some View {
        UnavailableView(title: title) {
            Image(systemName: icon)
        } description: {
            description
        } actions: {
            if let retry {
                Button("Try Again") { vm.retry(retry) }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: Layout.unavailableHeight)
    }

    private func SectionHead(_ section: SearchViewModel.Section, locked: SourceRecord.ID?)
        -> some View
    {
        let expandable = locked == nil && section.phase != .searching

        return HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(
                section.source.descriptor.icon, size: dimensions.size.icon32,
                cornerRadius: dimensions.radius.radius8)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(section.name)
                    .font(.headline)

                Subtitle(section, locked: locked != nil)
                    .font(.footnote)
                    .foregroundStyle(.muted)
            }

            Spacer()

            if let locked {
                Button("Unlock") {
                    Task { _ = await compositor.privacy.unlock(locked) }
                }
                .buttonStyle(.glass)
            } else if expandable {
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
                        match: vm.match(in: section.id, for: stub),
                        obscured: adultSources.blursCovers && stub.adult
                    )
                    .containerRelativeFrame(
                        .horizontal,
                        count: Layout.carouselVisible,
                        spacing: dimensions.spacing.space12
                    )
                    .tappable {
                        detailsOpens += 1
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
}

private struct ShortcutCard: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let start: Double
    var effect: Effect = .lap
    var action: () -> Void = {}

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Effect {
        case lap
        case sheen
    }

    private enum Layout {
        static let sheenWidth: CGFloat = 0.35
        static let sheenOpacity = 0.14
        static let sheenTilt: Double = 20
        static let sheenDuration: TimeInterval = 1.6
        static let sheenRest: TimeInterval = 2.4
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)

            Text(detail)
                .font(.caption2)
                .foregroundStyle(.muted)
                .lineLimit(2)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space16)
        .background {
            ZStack {
                Palette.surface
                if effect == .sheen, !reduceMotion {
                    Sheen
                }
            }
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8))
            .allowsHitTesting(false)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "arrow.up.right")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(.brand)
                .padding(dimensions.spacing.space12)
        }
        .lapRing(radius: dimensions.radius.radius8, start: start, laps: effect == .lap)
        .accessibilityElement(children: .combine)
        .contentShape(.rect)
        .tappable(action: action)
    }

    private var Sheen: some View {
        GeometryReader { geo in
            LinearGradient(
                colors: [.clear, .white.opacity(Layout.sheenOpacity), .clear],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: geo.size.width * Layout.sheenWidth, height: geo.size.height * 3)
            .rotationEffect(.degrees(Layout.sheenTilt))
            .phaseAnimator([CGFloat(-1), 1]) { content, sweep in
                content.offset(
                    x: geo.size.width * (0.5 - Layout.sheenWidth / 2) + sweep * geo.size.width,
                    y: -geo.size.height)
            } animation: { sweep in
                sweep == 1
                    ? .easeInOut(duration: Layout.sheenDuration).delay(Layout.sheenRest) : nil
            }
        }
    }

}

private struct LapRing: ViewModifier {
    let radius: CGFloat
    let start: Double
    let laps: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lap = 0.0

    private enum Layout {
        static let ringWidth: CGFloat = 2
        static let ringGap: CGFloat = 3
        static let ringTrack = 0.12
        static let segment = 0.18
        static let lapDuration: TimeInterval = 3.2
    }

    func body(content: Content) -> some View {
        let outset = Layout.ringGap + Layout.ringWidth / 2
        let ring = radius + outset

        content
            .overlay {
                ZStack {
                    RoundedRectangle(cornerRadius: ring)
                        .stroke(.textPrimary.opacity(Layout.ringTrack), lineWidth: Layout.ringWidth)
                    if laps {
                        Lap(phase: start + lap, length: Layout.segment, radius: ring)
                            .stroke(
                                .textPrimary,
                                style: StrokeStyle(lineWidth: Layout.ringWidth, lineCap: .round))
                    }
                }
                .padding(-outset)
                .allowsHitTesting(false)
            }
            .onAppear {
                guard !reduceMotion, laps else { return }
                withAnimation(
                    .easeInOut(duration: Layout.lapDuration).repeatForever(autoreverses: false)
                ) {
                    lap = 1
                }
            }
    }

    private struct Lap: Shape {
        var phase: Double
        let length: Double
        let radius: CGFloat

        var animatableData: Double {
            get { phase }
            set { phase = newValue }
        }

        func path(in rect: CGRect) -> Path {
            let track = RoundedRectangle(cornerRadius: radius).path(in: rect)
            let from = phase.truncatingRemainder(dividingBy: 1)
            let to = from + length
            guard to > 1 else { return track.trimmedPath(from: from, to: to) }
            var path = track.trimmedPath(from: from, to: 1)
            path.addPath(track.trimmedPath(from: 0, to: to - 1))
            return path
        }
    }
}

extension View {
    fileprivate func lapRing(radius: CGFloat, start: Double = 0, laps: Bool = true) -> some View {
        modifier(LapRing(radius: radius, start: start, laps: laps))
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
