//
//  PanelBookmarkDetailScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 23/8/2026.
//

import Kingfisher
import SwiftUI
import Tagged
import UIKit

struct PanelBookmarkDetailScreen: View {
    let bookmark: PanelBookmarkRecord
    let vm: PanelBookmarksViewModel

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var note: String
    @State private var chapterId: ChapterRecord.ID?
    @State private var isResolving = true
    @State private var reading: ReadingTarget?
    @State private var isPreviewing = false
    @State private var confirmingDelete = false
    @State private var copied = 0
    @State private var saved = 0
    @State private var actionFailure: Failure?

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        let page: Int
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

                    HStack(spacing: dimensions.spacing.space8) {
                        Text("Page \(bookmark.index + 1)")
                        Text("·")
                        LiveRelativeText(date: bookmark.createdDate)
                    }
                    .font(.caption)
                    .foregroundStyle(.muted)
                }

                TextField("Add a note", text: $note, axis: .vertical)
                    .font(.subheadline)
                    .padding(dimensions.spacing.space12)
                    .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius12))
                    .onSubmit { saveNote() }

                OpenChapterButton
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .navigationTitle("Panel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Actions }
        .navigationDestination(item: $reading) { target in
            ReaderScreen(
                seriesId: target.seriesId,
                chapterId: target.chapterId,
                startingPage: target.page
            )
        }
        .fullScreenCover(isPresented: $isPreviewing) {
            if let url = panelURL {
                PanelPreview(url: url, onCopy: copyImage, onSave: saveImage)
            }
        }
        .alert("Delete Panel?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                Task {
                    await vm.delete(bookmark)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the saved image and its note. It can't be undone.")
        }
        .alert(
            actionFailure?.title ?? "",
            isPresented: Binding(
                get: { actionFailure != nil }, set: { if !$0 { actionFailure = nil } }),
            presenting: actionFailure
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
        .sensoryFeedback(.success, trigger: copied)
        .sensoryFeedback(.success, trigger: saved)
        .task {
            chapterId = await vm.resolveChapter(for: bookmark)
            isResolving = false
        }
        .onDisappear { saveNote() }
    }

    @ViewBuilder
    private var Cover: some View {
        let shape = RoundedRectangle(cornerRadius: dimensions.radius.radius12)

        if let panelURL {
            Button { isPreviewing = true } label: {
                KFImage(panelURL)
                    .resizable()
                    .placeholder { shape.fill(.primary.opacity(0.1)) }
                    .fade(duration: 0.25)
                    .scaledToFit()
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .clipShape(shape)
            .accessibilityLabel("View panel full screen")
        } else {
            ContentUnavailableView(
                "Panel Image Missing",
                systemImage: "photo.badge.exclamationmark",
                description: Text("The saved image is no longer on this device.")
            )
            .frame(maxWidth: .infinity, minHeight: 240)
            .background(Palette.surface, in: shape)
        }
    }

    private var OpenChapterButton: some View {
        Button {
            guard let chapterId else { return }
            reading = ReadingTarget(
                seriesId: bookmark.seriesId,
                chapterId: chapterId,
                page: bookmark.index
            )
        } label: {
            HStack {
                Spacer()
                if isResolving {
                    ProgressView()
                } else {
                    Text(chapterId != nil ? "Open in Reader" : "Chapter Unavailable")
                }
                Spacer()
            }
            .padding(.vertical, dimensions.spacing.space12)
        }
        .buttonStyle(.glassProminent)
        .disabled(isResolving || chapterId == nil)
    }

    @ToolbarContentBuilder
    private var Actions: some ToolbarContent {
        if let panelURL {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("View Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
                    isPreviewing = true
                }

                ShareLink(item: panelURL) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }

                Menu {
                    Button("Copy", systemImage: "doc.on.doc", action: copyImage)
                    Button("Save to Photos", systemImage: "square.and.arrow.down", action: saveImage)
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        confirmingDelete = true
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    confirmingDelete = true
                }
            }
        }
    }

    private var panelURL: URL? {
        vm.cover(for: bookmark)
    }

    private func saveNote() {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != (bookmark.note ?? ""), let id = bookmark.id else { return }
        Task { await vm.setNote(trimmed.isEmpty ? nil : trimmed, for: id) }
    }

    private func copyImage() {
        guard let image = image() else {
            reportMissingImage()
            return
        }
        UIPasteboard.general.image = image
        copied += 1
    }

    private func saveImage() {
        guard let image = image() else {
            reportMissingImage()
            return
        }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        saved += 1
    }

    private func image() -> UIImage? {
        panelURL.flatMap { UIImage(contentsOfFile: $0.path(percentEncoded: false)) }
    }

    private func reportMissingImage() {
        actionFailure = Failure(
            title: "Panel Image Missing",
            message: "The saved image is no longer on this device.",
            isRetryable: false
        )
    }
}

private struct PanelPreview: View {
    let url: URL
    let onCopy: () -> Void
    let onSave: () -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero

    private enum Layout {
        static let doubleTapScale: CGFloat = 2.5
        static let minScale: CGFloat = 1
        static let maxScale: CGFloat = 6
        static let settle: Animation = .spring(response: 0.3, dampingFraction: 0.8)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            KFImage(url)
                .resizable()
                .placeholder { ProgressView().tint(.white) }
                .scaledToFit()
                .scaleEffect(scale)
                .offset(offset)
                .gesture(magnify.simultaneously(with: pan))
                .onTapGesture(count: 2) { toggleZoom() }
                .contextMenu {
                    ShareLink(item: url) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    Button("Copy", systemImage: "doc.on.doc", action: onCopy)
                    Button("Save to Photos", systemImage: "square.and.arrow.down", action: onSave)
                }
        }
        .safeAreaInset(edge: .top) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            }
            .buttonStyle(.plain)
            .glassEffect(.clear.interactive(), in: .circle)
            .accessibilityLabel("Close")
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(dimensions.screenMargin)
        }
        .preferredColorScheme(.dark)
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { scale = min(max($0.magnification, Layout.minScale), Layout.maxScale) }
            .onEnded { _ in settle() }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { if scale > Layout.minScale { offset = $0.translation } }
            .onEnded { _ in settle() }
    }

    private func toggleZoom() {
        withAnimation(Layout.settle) {
            scale = scale > Layout.minScale ? Layout.minScale : Layout.doubleTapScale
            offset = .zero
        }
    }

    private func settle() {
        guard scale <= Layout.minScale else { return }
        withAnimation(Layout.settle) {
            scale = Layout.minScale
            offset = .zero
        }
    }
}
