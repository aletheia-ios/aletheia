//
//  TakeoverCandidatesScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/9/2026.
//

import SwiftUI

struct TakeoverCandidatesScreen: View {
    let candidates: [SourceInstaller.Staged.Candidate]
    @Binding var migrating: Set<Int64>

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var query = ""

    private enum Layout {
        static let coverWidth: CGFloat = 58
        static let coverHeight: CGFloat = 70
    }

    private var ids: Set<Int64> { Set(candidates.map(\.seriesId)) }
    private var all: Bool { !ids.isEmpty && migrating.isSuperset(of: ids) }
    private var picked: Int { migrating.intersection(ids).count }

    var body: some View {
        ScrollViewReader { proxy in
            Content
                .listStyle(.insetGrouped)
                .listSectionSpacing(.compact)
                .scrollIndicators(.hidden)
                .overlay(alignment: .trailing) { Index(proxy) }
        }
        .navigationTitle("Series to Move")
        .navigationSubtitle(Text("\(picked) of ^[\(candidates.count) series](inflect: true)"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(all ? "Select None" : "Select All") {
                    withAnimation(.smooth(duration: 0.2)) {
                        if all {
                            migrating.subtract(ids)
                        } else {
                            migrating.formUnion(ids)
                        }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    @ViewBuilder
    private var Content: some View {
        if groups.isEmpty {
            List {
                ContentUnavailableView.search(text: query)
                    .listRowSeparator(.hidden)
            }
        } else {
            List {
                Section {
                    Searchbar(
                        searchText: $query,
                        placeholder: "Search \(candidates.count) series")
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ForEach(groups) { group in
                    Section {
                        ForEach(group.candidates) { candidate in
                            Row(candidate)
                                .id(candidate.id)
                        }
                    } header: {
                        Text(group.letter)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func Index(_ proxy: ScrollViewProxy) -> some View {
        if letters.count > 1 {
            AlphabetIndex(letters: letters) { letter in
                guard let first = groups.first(where: { $0.letter == letter })?.candidates.first
                else { return }
                withAnimation(.smooth) { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
    }

    private func Row(_ candidate: SourceInstaller.Staged.Candidate) -> some View {
        let ticked = migrating.contains(candidate.seriesId)

        return HStack(spacing: dimensions.spacing.space12) {
            CoverImage(url: compositor.assets.local(for: candidate.path) ?? candidate.cover)
                .frame(width: Layout.coverWidth, height: Layout.coverHeight)
                .clipped()
                .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))

            Text(candidate.title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(2)

            Spacer(minLength: 0)

            Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(ticked ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.quaternary))
        }
        .contentShape(.rect)
        .tappable {
            withAnimation(.smooth(duration: 0.2)) {
                if ticked {
                    migrating.remove(candidate.seriesId)
                } else {
                    migrating.insert(candidate.seriesId)
                }
            }
        }
    }
}

extension TakeoverCandidatesScreen {
    fileprivate struct Group: Identifiable {
        let letter: String
        let candidates: [SourceInstaller.Staged.Candidate]
        var id: String { letter }
    }

    fileprivate var groups: [Group] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)

        let matching =
            trimmed.isEmpty
            ? candidates
            : candidates.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }

        return Dictionary(grouping: matching) { AlphabetIndex.letter(for: $0.title) }
            .map { Group(letter: $0.key, candidates: $0.value) }
            .sorted { $0.letter < $1.letter }
    }

    fileprivate var letters: [String] {
        groups.map(\.letter)
    }
}
