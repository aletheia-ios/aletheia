//
//  PickedForYouScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct PickedForYouScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.scenePhase) private var scenePhase

    @State private var vm: PickedForYouModel?
    @State private var available: Bool?
    @State private var searching: GlobalSearch?
    @State private var owned: Set<Int32> = []
    @State private var scrolled: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)
    @State private var wrapped: WeeklyWrapped?
    @State private var showingWrapped = false
    @State private var waiting = true
    @State private var appeared = false
    @AppStorage(Preferences.Key.wrappedShownDay) private var wrappedShownDay = 0

    private enum Layout {
        static let rewindAfter: CGFloat = 600
        static let unavailableHeight: CGFloat = 240
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                Text("Weighted toward your last 7 days of reading, refreshed each day.")
                    .font(.subheadline)
                    .foregroundStyle(.muted)

                ZStack(alignment: .top) {
                    if !waiting {
                        Content
                    }
                }
                .animation(.settle, value: vm?.phase)
                .animation(.settle, value: available)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.bottom, dimensions.screenMargin)
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .onScrollGeometryChange(for: CGFloat.self) {
            $0.contentOffset.y + $0.contentInsets.top
        } action: {
            scrolled = $1
        }
        .background {
            ZStack(alignment: .bottomTrailing) {
                Color.canvas
                HalftoneMark()
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if scrolled > Layout.rewindAfter {
                BackToTopButton(position: $position)
                    .padding(dimensions.screenMargin)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.settle, value: scrolled > Layout.rewindAfter)
        .onAppear {
            appeared = true
            vm?.showing = scenePhase == .active
            vm?.resume()
        }
        .onDisappear {
            appeared = false
            vm?.showing = false
        }
        .onChange(of: scenePhase) { _, phase in
            vm?.showing = appeared && phase == .active
            if appeared, phase == .active { vm?.resume() }
        }
        .navigationTitle("Picked for You")
        .toolbarTitleDisplayMode(.automatic)
        .toolbar {
            if wrapped != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Replay Your Week", systemImage: "play.circle") { showingWrapped = true }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .task {
            available = await compositor.recommendations.service.readsLibrary
            guard available == true, vm == nil else {
                waiting = false
                return
            }
            let model = PickedForYouModel(
                service: compositor.recommendations.service, database: compositor.database)
            vm = model
            model.showing = appeared && scenePhase == .active
            model.load()

            let today = Date.now.localDayKey
            if wrappedShownDay == today { waiting = false }
            wrapped = await WeeklyWrapped.load(
                database: compositor.database, service: compositor.recommendations.service,
                privacy: compositor.privacy)
            if wrapped != nil, wrappedShownDay != today {
                wrappedShownDay = today
                showingWrapped = true
            }
            waiting = false

            if let library = try? await LibrarySeries.read(from: compositor.database, reads: false)
            {
                owned = (try? await compositor.recommendations.service.owned(library)) ?? []
            }
        }
        .fullScreenCover(isPresented: $showingWrapped) {
            if let wrapped {
                WeeklyWrappedStory(wrapped: wrapped) { showingWrapped = false }
            }
        }
        .navigationDestination(item: $searching) { search in
            SeriesSearchScreen(query: search.text)
        }
    }

    @ViewBuilder
    private var Content: some View {
        if available == false {
            UnavailableView("Picked for You Needs v4", systemImage: "sparkles") {
                Text(
                    "Choose the v4 model in Settings > Recommendations to get picks from what you read."
                )
            }
            .frame(maxWidth: .infinity, minHeight: Layout.unavailableHeight)
            .transition(.opacity)
        } else if let vm, vm.phase == .content {
            RecommendationFeed(
                results: vm.picks.map {
                    StoryResult(recommendation: $0, inLibrary: owned.contains($0.id))
                }
            ) { searching = GlobalSearch($0.title) }
            .padding(.top, dimensions.spacing.space8)
            .transition(.opacity)
        } else if vm?.phase == .empty {
            UnavailableView("Nothing Picked Yet", systemImage: "sparkles") {
                Text("Read a few more series and picks will show up here.")
            }
            .frame(maxWidth: .infinity, minHeight: Layout.unavailableHeight)
            .transition(.opacity)
        } else {
            RecommendationFeedSkeleton()
                .padding(.top, dimensions.spacing.space8)
                .transition(.opacity)
        }
    }
}
