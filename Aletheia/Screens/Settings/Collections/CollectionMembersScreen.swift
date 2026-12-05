//
//  CollectionMembersScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

struct CollectionMembersScreen: View {
    let vm: CollectionSettingsViewModel
    let collection: CollectionRecord

    @Environment(\.dimensions) private var dimensions
    @Environment(\.router) private var router

    @Namespace private var zoom
    @State private var removing: CollectionSettingsViewModel.Member?
    @State private var query = ""
    @State private var showingFilters = false
    @State private var detailsOpens = 0
    @State private var pushes = 0

    private var isSmart: Bool {
        collection.rule != nil
    }

    private enum Layout {
        static let coverWidth: CGFloat = 78
        static let coverAspect: CGFloat = 11 / 16
        static let skeletonRows = 4
        static let skeletonTitleWidths: [CGFloat] = [140, 96, 172, 118]
        static let skeletonBarHeight: CGFloat = 12
    }

    var body: some View {
        ScrollViewReader { proxy in
            Content
                .listStyle(.insetGrouped)
                .listSectionSpacing(.compact)
                .scrollIndicators(.hidden)
                .overlay(alignment: .trailing) { Index(proxy) }
        }
        .searchable(
            text: $query, placement: .navigationBarDrawer,
            prompt: "Search \(vm.members.count) series"
        )
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationTitle(collection.name)
        .navigationSubtitle(Text("^[\(vm.members.count) series](inflect: true)"))
        .navigationDestination(isPresented: $showingFilters) {
            CollectionRuleScreen(vm: vm, collection: collection)
        }
        .alert(
            "Remove \(removing?.title ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { member in
            Button("Remove", role: .destructive) {
                if let id = collection.id {
                    Task { await vm.remove(member.id, from: id) }
                }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: { member in
            Text(
                member.inLibrary
                    ? "It stays in your library." : "This series is no longer in your library.")
        }
    }

    @ViewBuilder
    private func Index(_ proxy: ScrollViewProxy) -> some View {
        if phase == .content, letters.count > 1 {
            AlphabetIndex(letters: letters) { letter in
                guard let first = groups.first(where: { $0.letter == letter })?.members.first
                else { return }
                withAnimation(.smooth) { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }
}

extension CollectionMembersScreen {
    fileprivate struct Group: Identifiable {
        let letter: String
        let members: [CollectionSettingsViewModel.Member]
        var id: String { letter }
    }

    fileprivate var phase: LoadPhase {
        if vm.isLoadingMembers && vm.members.isEmpty { return .pending }
        if vm.members.isEmpty { return .empty }
        return groups.isEmpty ? .failed : .content
    }

    fileprivate var groups: [Group] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)

        let matching =
            trimmed.isEmpty
            ? vm.members
            : vm.members.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }

        let sorted = matching.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }

        return Dictionary(grouping: sorted, by: Self.letter(for:))
            .map { Group(letter: $0.key, members: $0.value) }
            .sorted { $0.letter < $1.letter }
    }

    fileprivate var letters: [String] {
        groups.map(\.letter)
    }

    fileprivate nonisolated static func letter(
        for member: CollectionSettingsViewModel.Member
    ) -> String {
        AlphabetIndex.letter(for: member.title)
    }
}

extension CollectionMembersScreen {
    @ViewBuilder
    fileprivate var Content: some View {
        switch phase {
        case .pending:
            List {
                MembersSkeleton
                    .listRowSeparator(.hidden)
            }

        case .empty:
            List {
                UnavailableView("No Series", systemImage: "books.vertical") {
                    Text(
                        isSmart
                            ? "Nothing matches these filters yet."
                            : "Open a series and add it to this collection from its page."
                    )
                } actions: {
                    if !isSmart {
                        Button("Open Library") { router.tab = .library }
                            .buttonStyle(.glassProminent)
                    } else if collection.ruleEnabled {
                        Button("Edit Filters") {
                            pushes += 1
                            showingFilters = true
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                .listRowSeparator(.hidden)
            }

        case .failed:
            List {
                UnavailableView.search(text: query)
                    .listRowSeparator(.hidden)
            }

        case .content:
            List {
                if isSmart {
                    Section {
                        Banner(
                            "Filled by Smart Filters",
                            message:
                                "To take one out, change the filters so it no longer matches, then rebuild the collection",
                            systemImage: "line.3.horizontal.decrease",
                            tone: .brand
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }

                ForEach(groups) { group in
                    Section {
                        ForEach(group.members) { member in
                            MemberRow(member)
                                .id(member.id)
                                .listRowInsets(
                                    EdgeInsets(
                                        top: 0,
                                        leading: 0,
                                        bottom: 0,
                                        trailing: dimensions.spacing.space16
                                    )
                                )
                                .swipeActions(edge: .trailing) {
                                    if !isSmart {
                                        Button(
                                            "Remove", systemImage: "minus.circle",
                                            role: .destructive
                                        ) {
                                            removing = member
                                        }
                                    }
                                }
                        }
                    } header: {
                        Text(group.letter)
                    }
                }
            }
        }
    }

    fileprivate func sourceID(_ member: CollectionSettingsViewModel.Member) -> String {
        "\(String(describing: collection.id))-\(member.id)"
    }

    fileprivate func MemberRow(_ member: CollectionSettingsViewModel.Member) -> some View {
        NavigationLink {
            DetailsScreen(entry: .library(member.id))
                .navigationTransition(.zoom(sourceID: sourceID(member), in: zoom))
        } label: {
            MemberLabel(member)
        }
        .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
    }

    fileprivate func MemberLabel(_ member: CollectionSettingsViewModel.Member) -> some View {
        LibrarySeriesRow(
            title: member.title,
            detail: member.inLibrary ? nil : Text("Not in your library"),
            cover: member.cover,
            sourceID: member.sourceId,
            zoom: ZoomSource(id: sourceID(member), namespace: zoom)
        )
    }

    fileprivate var MembersSkeleton: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { index in
                HStack(spacing: dimensions.spacing.space12) {
                    RoundedRectangle(
                        cornerRadius: dimensions.radius.radius8, style: .continuous
                    )
                    .fill(.quaternary)
                    .aspectRatio(Layout.coverAspect, contentMode: .fit)
                    .frame(width: Layout.coverWidth)

                    Capsule()
                        .fill(.quaternary)
                        .frame(
                            width: Layout.skeletonTitleWidths[
                                index % Layout.skeletonTitleWidths.count],
                            height: Layout.skeletonBarHeight)

                    Spacer(minLength: 0)
                }
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
