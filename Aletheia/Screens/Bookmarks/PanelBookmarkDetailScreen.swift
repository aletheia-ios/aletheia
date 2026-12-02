//
//  PanelBookmarkDetailScreen.swift
//  Aletheia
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

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @Namespace private var zoom
    @State private var note: String
    @State private var context: PanelBookmarksViewModel.PanelContext?
    @State private var reading: ReadingTarget?
    @State private var isPreviewing = false
    @State private var confirmingDelete = false
    @State private var copied = 0
    @State private var saved = 0
    @State private var detailsOpens = 0
    @State private var actionFailure: Failure?

    private struct ReadingTarget: Identifiable, Hashable {
        let seriesId: SeriesRecord.ID
        let chapterId: ChapterRecord.ID
        let page: Int
        var id: ChapterRecord.ID { chapterId }
    }

    private enum Layout {
        static let missingImageHeight: CGFloat = 240
        static let unavailableSeriesHeight: CGFloat = 180
        static let seriesCoverWidth: CGFloat = 82
        static let provenanceHeight: CGFloat = 120
    }

    init(bookmark: PanelBookmarkRecord, vm: PanelBookmarksViewModel) {
        self.bookmark = bookmark
        self.vm = vm
        _note = State(initialValue: bookmark.note ?? "")
    }

    private var seriesPhase: LoadPhase {
        guard let context else { return .pending }
        return context.series == nil ? .empty : .content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                Cover
                PanelActions
                Provenance

                TextField("Add a note", text: $note, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(3...5)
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
        .sensoryFeedback(.impact(weight: .medium), trigger: detailsOpens)
        .task {
            context = await vm.resolveContext(for: bookmark)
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
            UnavailableView("Image Unavailable", systemImage: "photo.badge.exclamationmark") {
                Text("The saved image is no longer on this device.")
            }
            .frame(maxWidth: .infinity, minHeight: Layout.missingImageHeight)
            .background(Palette.surface, in: shape)
        }
    }

    private var PanelActions: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                Label("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right")
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassEffect(
                        panelURL == nil ? .regular : .regular.interactive(),
                        in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                    )
                    .contentShape(.rect)
                    .tappable { isPreviewing = true }
                    .disabled(panelURL == nil)

                if let panelURL {
                    ShareLink(item: panelURL) {
                        SquareAction("square.and.arrow.up")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share")
                } else {
                    SquareAction("square.and.arrow.up", interactive: false)
                        .opacity(0.3)
                        .accessibilityHidden(true)
                }

                Image(systemName: "trash")
                    .fontWeight(.medium)
                    .foregroundStyle(.danger)
                    .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
                    .glassEffect(
                        .regular.interactive(),
                        in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                    )
                    .contentShape(.rect)
                    .tappable { confirmingDelete = true }
                    .accessibilityLabel("Delete Panel")
            }
        }
        .frame(height: dimensions.size.controlL)
    }

    private var Provenance: some View {
        ZStack {
            switch seriesPhase {
            case .content:
                if let series = context?.series {
                    NavigationLink {
                        DetailsScreen(entry: .library(series.id))
                            .navigationTransition(.zoom(sourceID: seriesZoomID, in: zoom))
                    } label: {
                        ProvenanceCard(
                            title: series.title,
                            cover: series.cover,
                            path: series.path,
                            sourceID: series.sourceId,
                            publication: series.publication,
                            classification: series.classification,
                            zoom: ZoomSource(id: seriesZoomID, namespace: zoom)
                        )
                    }
                    .buttonStyle(.pressable)
                    .simultaneousGesture(TapGesture().onEnded { detailsOpens += 1 })
                    .accessibilityHint("Opens series details")
                    .transition(.opacity)
                }

            case .empty:
                UnavailableView("Series Unavailable", systemImage: "books.vertical") {
                    Text("Series was removed from this device. Panel is still saved.")
                }
                .frame(maxWidth: .infinity, minHeight: Layout.unavailableSeriesHeight)
                .background(
                    Palette.surface,
                    in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                )
                .transition(.opacity)

            default:
                ProvenanceCard(
                    title: bookmark.seriesTitle,
                    publication: .Ongoing,
                    classification: .Safe
                )
                .redacted(reason: .placeholder)
                .shimmer()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.opacity)
            }
        }
        .animation(.settle, value: seriesPhase)
    }

    private func ProvenanceCard(
        title: String,
        cover: URL? = nil,
        path: String? = nil,
        sourceID: Int64? = nil,
        publication: Publication? = nil,
        classification: Classification? = nil,
        zoom: ZoomSource? = nil
    ) -> some View {
        HStack(spacing: 0) {
            CoverImage(
                url: compositor.assets.local(for: path) ?? cover,
                sourceID: sourceID,
                decode: .fit(
                    CGSize(
                        width: Layout.seriesCoverWidth,
                        height: Layout.provenanceHeight
                    ))
            )
            .frame(width: Layout.seriesCoverWidth)
            .frame(maxHeight: .infinity)
            .clipped()
            .zoomSource(zoom)

            HStack(alignment: .top, spacing: dimensions.spacing.space8) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(title.isEmpty ? bookmark.seriesTitle : title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Text(chapterLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(spacing: dimensions.spacing.space4) {
                        Text("Page \(bookmark.index + 1)")
                        Text("·")
                        LiveRelativeText(date: bookmark.createdDate)
                    }
                    .font(.caption)
                    .foregroundStyle(.muted)

                    Spacer(minLength: 0)

                    HStack(spacing: dimensions.spacing.space4) {
                        if let publication, publication != .Unknown {
                            Badge(text: publication.label, tone: publication.tone, size: .compact)
                        }
                        if let classification, classification != .Unknown {
                            Badge(
                                text: classification.label,
                                tone: classification.tone,
                                size: .compact
                            )
                        }
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity)
            }
            .padding(dimensions.spacing.space12)
        }
        .frame(minHeight: Layout.provenanceHeight)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .clipShape(.rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
        .contentShape(.rect)
    }

    private var OpenChapterButton: some View {
        Button {
            guard let chapterId = context?.chapterId else { return }
            reading = ReadingTarget(
                seriesId: bookmark.seriesId,
                chapterId: chapterId,
                page: bookmark.index
            )
        } label: {
            HStack {
                Spacer()
                if context == nil {
                    Spinner(tint: .onBrand)
                } else if context?.chapterId != nil {
                    Label("Open in Reader", systemImage: "book")
                } else {
                    Text("Chapter Unavailable")
                }
                Spacer()
            }
            .padding(.vertical, dimensions.spacing.space12)
        }
        .buttonStyle(.glassProminent)
        .disabled(context?.chapterId == nil)
    }

    private func SquareAction(
        _ systemImage: String,
        interactive: Bool = true
    ) -> some View {
        let glass: Glass = interactive ? .regular.interactive() : .regular

        return Image(systemName: systemImage)
            .fontWeight(.medium)
            .foregroundStyle(.primary)
            .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
            .glassEffect(
                glass,
                in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
            )
    }

    private var chapterLabel: String {
        let chapter = ReadingFormat.chapter(bookmark.chapterNumber)
        guard !bookmark.chapterTitle.isEmpty else { return chapter }
        return "\(chapter) · \(bookmark.chapterTitle)"
    }

    private var seriesZoomID: String {
        "panel-\(bookmark.id?.rawValue ?? 0)-series-\(bookmark.seriesId.rawValue)"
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
        #if DEBUG
        if DemoMode.faults("bookmarks-image") { return nil }
        #endif

        return panelURL.flatMap { UIImage(contentsOfFile: $0.path(percentEncoded: false)) }
    }

    private func reportMissingImage() {
        actionFailure = Failure(
            title: "Image Unavailable",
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
                .placeholder { Spinner(tint: .white) }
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
