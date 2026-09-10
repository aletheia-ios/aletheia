//
//  CollectionMembersScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI

struct CollectionMembersScreen: View {
    let vm: CollectionSettingsViewModel
    let collection: CollectionRecord

    @Environment(\.dimensions) private var dimensions

    @Namespace private var zoom
    @State private var removing: CollectionSettingsViewModel.Member?
    @State private var query = ""

    @State private var headerHidden = false
    @State private var headerHeight: CGFloat = 0
    @State private var safeTop: CGFloat = 0

    private var isSmart: Bool {
        collection.rule != nil
    }

    private enum Layout {
        static let coverWidth: CGFloat = 58
        static let coverHeight: CGFloat = 70
        static let skeletonRows = 4
        static let skeletonTitleWidths: [CGFloat] = [140, 96, 172, 118]
        static let skeletonBarHeight: CGFloat = 12
        static let threshold: CGFloat = 6
        static let settle: Animation = .smooth(duration: 0.25)
    }

    var body: some View {
        ScrollViewReader { proxy in
            Content
                .listStyle(.insetGrouped)
                .listSectionSpacing(.compact)
                .scrollIndicators(.hidden)
                .contentMargins(.top, headerHeight, for: .scrollContent)
                .overlay(alignment: .top) { Header }
                .overlay(alignment: .trailing) { Index(proxy) }
                .onGeometryChange(for: CGFloat.self) {
                    $0.safeAreaInsets.top
                } action: {
                    safeTop = $0
                }
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y
                } action: { old, new in
                    if new <= headerHeight {
                        if headerHidden { headerHidden = false }
                    } else if abs(new - old) > Layout.threshold {
                        let downward = new > old
                        if headerHidden != downward { headerHidden = downward }
                    }
                }
        }
        .navigationTitle(collection.name)
        .navigationSubtitle(Text("^[\(vm.members.count) series](inflect: true)"))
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
            if member.inLibrary {
                Text("It stays in your library.")
            } else {
                Text("This series is no longer in your library.")
            }
        }
    }

    private var Header: some View {
        Searchbar(searchText: $query, placeholder: "Search \(vm.members.count) series")
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space12)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                headerHeight = $0
            }
            .offset(y: headerHidden ? -(headerHeight + safeTop) : 0)
            .opacity(headerHidden ? 0 : 1)
            .allowsHitTesting(!headerHidden)
            .animation(Layout.settle, value: headerHidden)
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
                ContentUnavailableView {
                    Label("No Series", systemImage: "books.vertical")
                } description: {
                    Text(
                        isSmart
                            ? "Nothing matches these filters yet."
                            : "Open a series and add it to this collection from its page."
                    )
                }
                .listRowSeparator(.hidden)
            }

        case .failed:
            List {
                ContentUnavailableView.search(text: query)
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
    }

    fileprivate func MemberLabel(_ member: CollectionSettingsViewModel.Member) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            CoverImage(url: member.cover)
                .frame(width: Layout.coverWidth, height: Layout.coverHeight)
                .clipped()
                .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
                .matchedTransitionSource(id: sourceID(member), in: zoom)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(member.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(2)

                if !member.inLibrary {
                    Text("Not in your library")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    fileprivate var MembersSkeleton: some View {
        VStack(spacing: dimensions.spacing.space16) {
            ForEach(0..<Layout.skeletonRows, id: \.self) { index in
                HStack(spacing: dimensions.spacing.space12) {
                    RoundedRectangle(
                        cornerRadius: dimensions.radius.radius8, style: .continuous
                    )
                    .fill(.quaternary)
                    .frame(width: Layout.coverWidth, height: Layout.coverHeight)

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
