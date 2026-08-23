//
//  PanelBookmarksScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Kingfisher
import SwiftUI

struct PanelBookmarksScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: PanelBookmarksViewModel?
    @State private var route: PanelBookmarkRecord.ID?

    private let columns = [
        GridItem(.adaptive(minimum: 140), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            if let vm {
                if vm.bookmarks.isEmpty, !vm.isLoading {
                    ContentUnavailableView(
                        "No Saved Panels Yet",
                        systemImage: "bookmark",
                        description: Text(
                            "Long-press a page in the reader and choose \"Save Panel\" to save it here."
                        )
                    )
                } else {
                    LazyVGrid(columns: columns, spacing: dimensions.spacing.space12) {
                        ForEach(vm.bookmarks, id: \.id) { bookmark in
                            Card(bookmark, vm: vm)
                        }
                    }
                    .padding(.horizontal, dimensions.screenMargin)
                    .padding(.vertical, dimensions.spacing.space16)
                }
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle("Saved Panels")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $route) { id in
            if let vm, let bookmark = vm.bookmarks.first(where: { $0.id == id }) {
                PanelBookmarkDetailScreen(bookmark: bookmark, vm: vm)
            }
        }
        .task {
            let model = vm ?? PanelBookmarksViewModel(database: compositor.database, assets: compositor.assets)
            vm = model
            await model.load()
        }
    }

    private func Card(_ bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
            Cover(bookmark, vm: vm)

            Text(bookmark.seriesTitle)
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(1)

            Text(bookmark.chapterTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let note = bookmark.note, !note.isEmpty {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(.muted)
                    .lineLimit(2)
            }
        }
        .contentShape(.rect)
        .tappable { route = bookmark.id }
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) {
                Task { await vm.delete(bookmark) }
            }
        }
    }

    @ViewBuilder
    private func Cover(_ bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) -> some View {
        let shape = RoundedRectangle(cornerRadius: dimensions.radius.radius12)

        Group {
            if let cover = vm.cover(for: bookmark) {
                KFImage(cover)
                    .resizable()
                    .placeholder { shape.fill(.primary.opacity(0.1)) }
                    .fade(duration: 0.25)
                    .scaledToFill()
            } else {
                shape.fill(.primary.opacity(0.1))
            }
        }
        .aspectRatio(11 / 16, contentMode: .fit)
        .clipShape(shape)
        .clipped()
    }
}
