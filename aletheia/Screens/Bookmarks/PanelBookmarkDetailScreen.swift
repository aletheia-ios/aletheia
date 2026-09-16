//
//  PanelBookmarkDetailScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Kingfisher
import SwiftUI
import Tagged

struct PanelBookmarkDetailScreen: View {
    let bookmark: PanelBookmarkRecord
    let vm: PanelBookmarksViewModel

    @Environment(\.dimensions) private var dimensions

    @State private var note: String
    @State private var chapterId: ChapterRecord.ID?
    @State private var isResolving = true
    @State private var reading: ReadingTarget?

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        var id: ChapterRecord.ID { chapterId }
    }

    init(bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) {
        self.bookmark = bookmark
        self.vm = vm
        _note = State(initialValue: bookmark.note ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                Cover

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(bookmark.seriesTitle)
                        .font(.title3)
                        .fontWeight(.semibold)

                    Text(bookmark.chapterTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    LiveRelativeText(date: bookmark.createdDate)
                        .font(.caption)
                        .foregroundStyle(.muted)
                }

                TextField("Add a note", text: $note, axis: .vertical)
                    .font(.subheadline)
                    .padding(dimensions.spacing.space12)
                    .background(.primary.opacity(0.04), in: .rect(cornerRadius: dimensions.radius.radius12))
                    .onSubmit { saveNote() }

                OpenChapterButton
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .navigationTitle("Panel")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $reading) { target in
            ReaderScreen(seriesId: target.seriesId, chapterId: target.chapterId)
        }
        .task {
            chapterId = await vm.resolveChapter(for: bookmark)
            isResolving = false
        }
        .onDisappear { saveNote() }
    }

    private var Cover: some View {
        let shape = RoundedRectangle(cornerRadius: dimensions.radius.radius12)

        return Group {
            if let cover = vm.cover(for: bookmark) {
                KFImage(cover)
                    .resizable()
                    .placeholder { shape.fill(.primary.opacity(0.1)) }
                    .fade(duration: 0.25)
                    .scaledToFit()
            } else {
                shape.fill(.primary.opacity(0.1))
            }
        }
        .frame(maxWidth: .infinity)
        .clipShape(shape)
    }

    private var OpenChapterButton: some View {
        Button {
            guard let chapterId else { return }
            reading = ReadingTarget(seriesId: bookmark.seriesId, chapterId: chapterId)
        } label: {
            HStack {
                Spacer()
                if isResolving {
                    ProgressView()
                } else {
                    Text(chapterId != nil ? "Open Chapter" : "Chapter Unavailable")
                }
                Spacer()
            }
            .padding(.vertical, dimensions.spacing.space12)
        }
        .buttonStyle(.glassProminent)
        .disabled(isResolving || chapterId == nil)
    }

    private func saveNote() {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != (bookmark.note ?? ""), let id = bookmark.id else { return }
        Task { await vm.setNote(trimmed.isEmpty ? nil : trimmed, for: id) }
    }
}
