//
//  StorySearchScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/10/2026.
//

import Observation
import SwiftUI

struct StorySearchScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: StorySearchModel?
    @State private var available: Bool?
    @State private var text = ""
    @State private var submitted = ""
    @State private var attempt = 0
    @State private var recents: [String] = []
    @State private var searching: GlobalSearch?
    @State private var composerHeight: CGFloat = 0
    @State private var scrolled: CGFloat = 0
    @State private var idleTop: CGFloat = 0
    @State private var fieldTop: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)
    @FocusState private var composing: Bool

    private enum Layout {
        static let rewindAfter: CGFloat = 600
        static let progressWidth: CGFloat = 200
        static let unavailableHeight: CGFloat = 240
        static let tips: [(LocalizedStringKey, LocalizedStringKey)] = [
            ("Describe what happens", "a villainess trying to avoid her doomed ending"),
            ("Start from a series you like", "like Solo Leveling, but a romance"),
            ("Narrow it down", "a manhwa, no harem"),
        ]
    }

    private var active: Bool { !submitted.isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space12) {
                ComposerSpace(active)

                Group {
                    if available == false {
                        UnavailableView("Story Search Needs v4", systemImage: "sparkles") {
                            Text(
                                "Choose the v4 model in Settings > Recommendations to find titles from a description."
                            )
                        }
                        .frame(minHeight: Layout.unavailableHeight)
                        .transition(.opacity)
                    } else if !active {
                        Idle
                            .transition(.opacity)
                    } else {
                        Results
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .animation(.settle, value: vm?.phase)
            }
            .padding(.bottom, dimensions.screenMargin)
            .frame(maxWidth: .infinity)
            .animation(.smooth(duration: 0.4), value: active)
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .scrollDisabled(!active)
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
        .safeAreaBar(edge: .bottom) { ComposerSpace(!active) }
        .overlay {
            VStack(spacing: 0) {
                if !active {
                    Spacer(minLength: 0)
                }
                Composer
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        composerHeight = $0
                    }
                    .onGeometryChange(for: CGFloat.self) {
                        $0.frame(in: .global).minY
                    } action: {
                        fieldTop = $0
                    }
                    .offset(y: active ? -scrolled : 0)
                if active {
                    Spacer(minLength: 0)
                }
            }
            .animation(.smooth, value: active)
            .clipped()
        }
        .overlay(alignment: .bottomTrailing) {
            if active, scrolled > Layout.rewindAfter {
                BackToTopButton(position: $position)
                    .padding(dimensions.screenMargin)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.settle, value: active && scrolled > Layout.rewindAfter)
        .navigationTitle("Search by Story")
        .toolbarTitleDisplayMode(.automatic)
        .task {
            recents = RecentSearches.stories.entries
            available = await compositor.recommendations.service.readsLibrary
        }
        .onChange(of: text) {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                submitted = ""
            }
        }
        .task(id: RunKey(query: submitted, available: available == true, attempt: attempt)) {
            guard active, available == true else { return }
            RecentSearches.stories.record(submitted)
            let model = StorySearchModel(
                service: compositor.recommendations.service, database: compositor.database)
            vm = model
            await model.run(submitted)
        }
        .onChange(of: active) { recents = RecentSearches.stories.entries }
        .navigationDestination(item: $searching) { search in
            SeriesSearchScreen(query: search.text)
        }
    }

    private struct RunKey: Equatable {
        let query: String
        let available: Bool
        let attempt: Int
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != submitted else { return }
        submitted = trimmed
    }

    private var Composer: some View {
        SearchComposer(
            text: $text, prompt: "Describe a story", focused: $composing, style: .compose,
            onSubmit: submit
        )
        .padding(.horizontal, dimensions.screenMargin)
        .padding(.top, active ? dimensions.spacing.space8 : 0)
        .padding(.bottom, active ? 0 : dimensions.spacing.space20)
    }

    @ViewBuilder
    private func ComposerSpace(_ shown: Bool) -> some View {
        if shown {
            Color.clear
                .frame(height: composerHeight)
        }
    }

    private var Idle: some View {
        VStack(spacing: dimensions.spacing.space16) {
            Tips

            RecentSearchList(
                store: .stories, entries: $recents,
                empty: "Your recent story searches are listed here."
            ) { entry in
                composing = false
                text = entry
                submitted = entry
            }
        }
        .padding(.top, dimensions.spacing.space8)
        .onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .global).minY
        } action: {
            idleTop = $0
        }
        .frame(height: max(fieldTop - idleTop - dimensions.spacing.space12, 0), alignment: .top)
    }

    private var Tips: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            ForEach(Layout.tips.indices, id: \.self) { index in
                let tip = Layout.tips[index]

                HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space8) {
                    Text(verbatim: "\u{2022}")
                        .font(.footnote)
                        .fontWeight(.bold)
                        .foregroundStyle(.muted)

                    VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                        Text(tip.0)
                            .font(.footnote)
                            .fontWeight(.semibold)

                        Text("\u{201C}\(Text(tip.1))\u{201D}")
                            .font(.footnote)
                            .italic()
                            .foregroundStyle(.muted)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var Results: some View {
        ZStack(alignment: .top) {
            switch vm?.phase ?? .searching {
            case .preparing(let progress):
                Preparing(progress)
                    .transition(.opacity)
            case .searching:
                RecommendationFeedSkeleton()
                    .padding(.top, dimensions.spacing.space16)
                    .transition(.opacity)
            case .content:
                RecommendationFeed(results: vm?.results ?? []) {
                    searching = GlobalSearch($0.title)
                }
                .padding(.top, dimensions.spacing.space16)
                .transition(.opacity)
            case .empty:
                UnavailableView("No Matching Titles", systemImage: "sparkle.magnifyingglass") {
                    Text("Try describing the story another way, or name a series it's like.")
                }
                .frame(minHeight: Layout.unavailableHeight)
                .transition(.opacity)
            case .failed:
                UnavailableView("Couldn't Search", systemImage: "exclamationmark.triangle") {
                    Text("Story search isn't working right now.")
                } actions: {
                    Button("Try Again") { attempt += 1 }
                }
                .frame(minHeight: Layout.unavailableHeight)
                .transition(.opacity)
            }
        }
        .animation(.settle, value: vm?.phase)
    }

    private func Preparing(_ progress: Double) -> some View {
        VStack(spacing: dimensions.spacing.space16) {
            if progress > 0 {
                ProgressView(value: progress)
                    .frame(maxWidth: Layout.progressWidth)
            } else {
                Spinner()
            }
            VStack(spacing: dimensions.spacing.space4) {
                Text("Getting Search Ready")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text("This only happens the first time you search.")
                    .font(.footnote)
                    .foregroundStyle(.muted)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: Layout.unavailableHeight)
    }
}

@MainActor
@Observable
final class StorySearchModel {
    enum Phase: Equatable {
        case preparing(Double)
        case searching
        case content
        case empty
        case failed
    }

    private(set) var phase: Phase = .searching
    private(set) var results: [StoryResult] = []

    @ObservationIgnored private let service: RecommendationsService
    @ObservationIgnored private let database: DatabaseClient

    private static let limit = 60

    private var isPreparing: Bool {
        if case .preparing = phase { true } else { false }
    }

    init(service: RecommendationsService, database: DatabaseClient) {
        self.service = service
        self.database = database
    }

    func run(_ text: String) async {
        phase = .searching

        do {
            #if DEBUG
                if DemoMode.holds("story-prepare") { phase = .preparing(0.4) }
                try await DemoMode.park("story-prepare")
                try await DemoMode.park("story-search")
                try DemoMode.fault("story-search")
            #endif

            try await service.prepareSearch { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self, self.phase == .searching || self.isPreparing else { return }
                    self.phase = .preparing(progress)
                }
            }
            phase = .searching
            let library = try await LibrarySeries.read(from: database, reads: false)
            var next = try await service.search(text, library: library, limit: Self.limit)

            #if DEBUG
                if DemoMode.holds("story-empty") { next = [] }
            #endif

            results = next
            phase = next.isEmpty ? .empty : .content
        } catch {
            guard !Failure.isCancellation(error) else { return }
            AppLog.shared.log(
                "story search failed - \(error)", level: .error, category: .recommendations)
            phase = .failed
        }
    }
}
