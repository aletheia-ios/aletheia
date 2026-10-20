//
//  DetailsContent.swift
//  aletheia
//
//  Created by Angelo Carasig on 12/8/2026.
//

import SwiftUI
import Tagged

struct DetailsContent: View {
    let composer: DetailsComposer
    let actions: Actions

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space20) {
            Spacer()
                .frame(height: DetailsBackdrop.heroHeight)

            HeaderSection(series: composer.series, actions: actions)
            ActionsSection(composer: composer, actions: actions)
            SynopsisSection(series: composer.series)
            TagsSection(series: composer.series)
            TrackingSection(
                tracking: composer.tracking, library: composer.library, actions: actions)
            SourcesSection(sources: composer.sources, refresh: composer.refresh, actions: actions)
            MetadataSection(series: composer.series, seriesId: composer.seriesId, actions: actions)
            ChaptersSection(composer: composer, actions: actions)
            DetailsRecommendations(
                phase: composer.recommendations.phase,
                results: composer.recommendations.results,
                themed: composer.recommendations.themed,
                owned: composer.recommendations.owned,
                onSearch: actions.search,
                onChooseModel: actions.openRecommendations,
                onRetry: { composer.recommendations.retry() }
            )
        }
        .padding(.horizontal, dimensions.spacing.space8)
        .padding(.bottom, dimensions.spacing.space48)
    }
}

extension DetailsContent {
    struct Actions {
        var openCovers: () -> Void
        var openTitles: () -> Void
        var searchAll: () -> Void
        var search: (String) -> Void
        var createCollection: () -> Void
        var openSetup: (Bool) -> Void
        var openEdit: () -> Void
        var openMerge: () -> Void
        var openSourceOrder: () -> Void
        var openScanlatorOrder: () -> Void
        var openLanguageOrder: () -> Void
        var openSplit: (DetailsComposer.Sources.Origin) -> Void
        var confirmRemove: (DetailsComposer.Sources.Origin) -> Void
        var link: (Tracker) -> Void
        var manage: (DetailsComposer.Tracking.Link) -> Void
        var connect: () -> Void
        var catchUp: (Int) -> Void
        var mark: (Bool, [Double]) -> Void
        var read: (DetailsComposer.Chapters.Row) -> Void
        var openRecommendations: () -> Void
        var openPanels: () -> Void
        var openHistory: () -> Void
        var openInsights: () -> Void
        var confirmReset: () -> Void
        var confirmDownloadUnread: () -> Void
        var confirmDownloadAll: () -> Void
        var downloadNext: (Int) -> Void
        var confirmDeleteDownloads: () -> Void
        var confirmDeleteRead: () -> Void
    }
}

private struct HeaderSection: View {
    let series: DetailsComposer.Series
    let actions: DetailsContent.Actions

    var body: some View {
        DetailsHeader(
            cover: series.cover,
            referer: series.referer,
            source: series.source,
            title: series.title,
            authors: series.authors,
            onOpenCovers: actions.openCovers,
            onOpenTitles: actions.openTitles,
            onSearchAll: actions.searchAll
        )
    }
}

private struct ActionsSection: View {
    let composer: DetailsComposer
    let actions: DetailsContent.Actions

    @State private var onScreen = true

    private var overflow: DetailsOverflowMenu {
        DetailsOverflowMenu(
            inLibrary: composer.library.inLibrary,
            canRefresh: composer.refresh.canStart,
            canRefreshMetadata: composer.refresh.canRefreshMetadata,
            duplicates: composer.identity.duplicates,
            onRefreshChapters: { Task { await composer.refreshChapters() } },
            onRefreshMetadata: { Task { await composer.refreshMetadata() } },
            onEditDetails: actions.openEdit,
            onMerge: actions.openMerge,
            onResetSeries: actions.confirmReset,
            onDownloadAll: actions.confirmDownloadAll,
            onDownloadUnread: actions.confirmDownloadUnread,
            onDownloadNext: actions.downloadNext,
            onDeleteRead: actions.confirmDeleteRead,
            onDeleteDownloads: actions.confirmDeleteDownloads,
            onMarkAll: { read in actions.mark(read, composer.chapters.chapters.map(\.number)) }
        )
    }

    var body: some View {
        let library = composer.library

        VStack(alignment: .leading, spacing: 0) {
            Busy(saving: library.saving) { busy in
                DetailsActions(
                    inLibrary: library.inLibrary,
                    isSaving: busy,
                    canToggle: library.canToggle,
                    status: library.status,
                    collections: library.collections,
                    overflow: overflow,
                    onToggleLibrary: {
                        Task {
                            let adding = !library.inLibrary
                            let wrote = await library.toggle()
                            actions.openSetup(adding && wrote)
                        }
                    },
                    onSetStatus: { status in Task { await library.set(status: status) } },
                    onToggleCollection: { id in Task { await library.toggle(collection: id) } },
                    onCreateCollection: actions.createCollection
                )
            }

            SectionFailure(failure: library.failure) { library.clear() }
        }
        .onScrollVisibilityChange(threshold: Layout.overflowThreshold) { visible in
            onScreen = visible
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    overflow
                } label: {
                    Image(systemName: "ellipsis")
                }
                .modifier(DetailsOverflowFlag(shown: overflow.flagged))
                .opacity(onScreen ? 0 : 1)
                .scaleEffect(onScreen ? Layout.hiddenScale : 1)
                .disabled(onScreen)
                .accessibilityHidden(onScreen)
                .accessibilityLabel("More actions")
                .accessibilityValue(overflow.flagged ? "Possible duplicate" : "")
                .animation(.settle, value: onScreen)
            }
            .sharedBackgroundVisibility(onScreen ? .hidden : .automatic)
        }
        .animation(.settle, value: library.failure)
    }

    private enum Layout {
        static let overflowThreshold: Double = 0.01
        static let hiddenScale: CGFloat = 0.8
    }
}

private struct SynopsisSection: View {
    let series: DetailsComposer.Series

    var body: some View {
        DetailsSynopsis(synopsis: series.synopsis)
    }
}

private struct TagsSection: View {
    let series: DetailsComposer.Series

    var body: some View {
        if !series.tags.isEmpty {
            DetailsTags(tags: series.tags)
        }
    }
}

private struct TrackingSection: View {
    let tracking: DetailsComposer.Tracking
    let library: DetailsComposer.Library
    let actions: DetailsContent.Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailsTracking(
                accounts: tracking.accounts,
                links: tracking.links,
                localProgress: tracking.furthest,
                enabled: library.inLibrary,
                needingSignIn: tracking.needingSignIn,
                syncing: tracking.syncing,
                onLink: actions.link,
                onOpen: actions.manage,
                onConnect: actions.connect,
                onRetry: { link in Task { await tracking.retry(link) } },
                onCatchUp: actions.catchUp,
                onPushLocal: { Task { await tracking.push() } }
            )

            SectionFailure(failure: tracking.failure) { tracking.clear() }
        }
        .animation(.settle, value: tracking.failure)
    }
}

private struct SourcesSection: View {
    let sources: DetailsComposer.Sources
    let refresh: DetailsComposer.Refresh
    let actions: DetailsContent.Actions

    var body: some View {
        if !sources.origins.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                DetailsSources(
                    origins: sources.origins,
                    retrying: refresh.retrying,
                    onSetPrimary: { id in Task { await sources.promote(id) } },
                    onReorder: { ids in Task { await sources.reorder(ids) } },
                    onSplit: { id in
                        guard let origin = sources.origins.first(where: { $0.id == id }) else {
                            return
                        }
                        actions.openSplit(origin)
                    },
                    onRemove: { id in
                        guard let origin = sources.origins.first(where: { $0.id == id }) else {
                            return
                        }
                        actions.confirmRemove(origin)
                    },
                    onRetry: { id in Task { await refresh.retry(id) } }
                )

                SectionFailure(failure: sources.failure) { sources.clear() }
            }
            .animation(.settle, value: sources.failure)
        }
    }
}

private struct MetadataSection: View {
    let series: DetailsComposer.Series
    let seriesId: SeriesRecord.ID?
    let actions: DetailsContent.Actions

    var body: some View {
        DetailsMetadata(
            classification: series.classification,
            publication: series.publication,
            readCount: series.readCount,
            totalCount: series.totalCount,
            lastFetchedDate: series.metadataFetchedDate,
            lastReadDate: series.lastReadDate,
            panelCount: series.panelCount,
            panelChapter: series.panelChapter,
            sessionCount: series.sessionCount,
            readSeconds: series.readSeconds,
            seriesId: seriesId,
            onOpenPanels: actions.openPanels,
            onOpenHistory: actions.openHistory,
            onOpenInsights: actions.openInsights
        )
    }
}

private struct ChaptersSection: View {
    let composer: DetailsComposer
    let actions: DetailsContent.Actions

    @Environment(\.compositor) private var compositor

    var body: some View {
        let chapters = composer.chapters

        VStack(alignment: .leading, spacing: 0) {
            DetailsChapters(
                chapters: chapters.chapters,
                isFetching: composer.refresh.fetching,
                cadence: composer.cadence.current,
                isForcing: composer.cadence.forcing,
                forceGlyph: composer.cadence.canForce ? composer.cadence.forceGlyph : nil,
                onForce: { Task { await composer.cadence.force() } },
                hasFetched: composer.series.chaptersFetchedDate != nil,
                sourceCount: composer.sources.origins.count,
                showAllChapters: chapters.showAll,
                numbering: chapters.numbering,
                sort: chapters.sort,
                continueFrom: chapters.started ? chapters.next?.id : nil,
                onShowAllChapters: { on in Task { await chapters.show(all: on) } },
                onNumbering: { value in Task { await chapters.set(numbering: value) } },
                onSort: { value in Task { await chapters.set(sort: value) } },
                onSources: actions.openSourceOrder,
                onScanlators: actions.openScanlatorOrder,
                onLanguages: actions.openLanguageOrder,
                onMark: actions.mark,
                downloads: compositor.downloads,
                onDownload: { id in
                    compositor.downloads.enqueue(chapter: ChapterRecord.ID(rawValue: id))
                },
                onCancelDownload: { id in
                    compositor.downloads.cancel(chapter: ChapterRecord.ID(rawValue: id))
                },
                onDelete: { id in
                    compositor.downloads.delete(chapter: ChapterRecord.ID(rawValue: id))
                },
                onOpen: actions.read
            )

            SectionFailure(failure: chapters.failure) { chapters.clear() }
        }
        .animation(.settle, value: chapters.failure)
    }
}
