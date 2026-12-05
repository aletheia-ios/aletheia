//
//  ReaderCommentsSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Kingfisher
import SwiftUI
import Tagged

struct ReaderCommentsSheet: View {
    let slot: ChapterSlot?
    let isLoading: Bool
    var supportsComments: (String) -> Bool
    var fetch: (ChapterSlot.Option, CommentPage.Token?) async throws -> CommentPage
    var fetchReplies: (ChapterSlot.Option, String) async throws -> [Comment]

    @Environment(\.dimensions) private var dimensions
    @Environment(\.openURL) private var openURL

    @State private var chosen: OriginRecord.ID?
    @State private var revealed: Set<String> = []

    @State private var comments: [Comment] = []
    @State private var next: CommentPage.Token?
    @State private var threadURL: URL?
    @State private var failure: Failure?
    @State private var isFetching = false
    @State private var generation = 0

    @State private var loaded: OriginRecord.ID?

    @State private var expanded: [String: [Comment]] = [:]
    @State private var expanding: Set<String> = []
    @State private var collapsed: Set<String> = []

    @State private var taps = 0

    private enum Layout {
        static let fade: TimeInterval = 0.25
        static let skeletonRows = 6
        static let avatarSize: CGFloat = 32
        static let iconSize: CGFloat = 16
        static let indent: CGFloat = 32
        static let indentCeiling = 2
        static let railWidth: CGFloat = 1
        static let connectorDrop: CGFloat = 0.9
        static let connectorReach: CGFloat = 12

        static let connectorInset: CGFloat = 8
        static let imageHeight: CGFloat = 160
        static let spoilerRadius: CGFloat = 6
    }

    enum Phase: Equatable {
        case loading
        case content
        case empty
        case unsupported
        case unavailable
        case failed
    }

    struct Origin: Identifiable, Hashable {
        let option: ChapterSlot.Option

        var id: OriginRecord.ID { option.originId }
        var slug: String? { option.sourceSlug }
        var name: String { option.sourceName ?? "Unavailable Source" }
        var icon: URL? { option.sourceIcon }
    }

    private var origins: [Origin] {
        guard let slot else { return [] }

        var result: [Origin] = []
        for option in slot.options where !result.contains(where: { $0.id == option.originId }) {
            result.append(Origin(option: option))
        }
        return result
    }

    private var selected: Origin? {
        origins.first { $0.id == chosen } ?? origins.first
    }

    private var phase: Phase {
        guard let selected else { return isLoading ? .loading : .unavailable }
        guard let slug = selected.slug, supportsComments(slug) else { return .unsupported }
        if failure != nil { return .failed }
        guard loaded == selected.id else { return .loading }
        return comments.isEmpty ? .empty : .content
    }

    private func load(reset: Bool) async {
        guard let selected, let slug = selected.slug, supportsComments(slug) else { return }

        if reset {
            generation += 1
            comments = []
            next = nil
            threadURL = nil
            failure = nil
            loaded = nil
            expanded = [:]
            expanding = []
            collapsed = []
        } else {
            guard !isFetching, next != nil else { return }
        }

        let mine = generation
        isFetching = true
        defer { if generation == mine { isFetching = false } }

        do {
            let page = try await fetch(selected.option, reset ? nil : next)
            guard generation == mine else { return }
            comments += page.items
            next = page.next
            threadURL = page.threadURL
            loaded = selected.id
        } catch {
            guard generation == mine, !Failure.isCancellation(error) else { return }
            AppLog.shared.log("chapter comments load failed - \(error)", category: .reader)
            failure = Failure(error, fallback: "Couldn't Load Comments")
        }
    }

    private func expand(_ commentId: String) async {
        guard let selected, expanded[commentId] == nil, !expanding.contains(commentId) else {
            return
        }

        let mine = generation
        expanding.insert(commentId)
        defer { if generation == mine { expanding.remove(commentId) } }

        do {
            let replies = try await fetchReplies(selected.option, commentId)
            guard generation == mine else { return }
            expanded[commentId] = replies
        } catch {
            guard generation == mine else { return }
            AppLog.shared.log("comment replies load failed - \(error)", category: .reader)
        }
    }

    var body: some View {
        Content
            .readerSheet(
                Text("Comments"),
                subtitle: Text(selected.map { OriginMarker.label($0.name, marker: captions[$0.id]) } ?? ""))
            .animation(.settle, value: phase)
            .task(id: selected?.id) { await load(reset: true) }
            .sensoryFeedback(.selection, trigger: chosen)
            .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }
}

extension ReaderCommentsSheet {
    fileprivate var Content: some View {
        VStack(spacing: 0) {
            Pills

            Stage
        }
    }

    @ViewBuilder
    fileprivate var Stage: some View {
        switch phase {
        case .content:
            Thread(comments)
                .transition(.opacity)

        case .loading:
            SheetSkeleton(rows: Layout.skeletonRows)
                .transition(.opacity)

        case .empty:
            UnavailableView("No Comments Yet", systemImage: "bubble") {
                Text("Nobody has posted on this chapter.")
            }
            .transition(.opacity)

        case .unsupported:
            UnavailableView("Comments Unavailable", systemImage: "questionmark.bubble") {
                Text(unsupportedMessage)
            }
            .transition(.opacity)

        case .unavailable:
            UnavailableView("No Comments", systemImage: "square.stack.3d.up.slash") {
                Text("No source has comments for this chapter.")
            }
            .transition(.opacity)

        case .failed:
            if let failure {
                FailureView(failure)
                    .transition(.opacity)
            }
        }
    }

    private var unsupportedMessage: String {
        let name = selected?.name ?? "This source"

        return origins.count > 1
            ? "Comments aren't supported for \(name) yet. Try another source."
            : "Comments aren't supported for \(name) yet."
    }

    fileprivate func FailureView(_ failure: Failure) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again", systemImage: "arrow.clockwise") {
                    taps += 1
                    Task { await load(reset: true) }
                }
            }
        }
    }

    fileprivate func LinkOut(_ label: Text) -> some View {
        Button {
            taps += 1
            if let threadURL { openURL(threadURL) }
        } label: {
            HStack(spacing: dimensions.spacing.space4) {
                label
                Image(systemName: "arrow.up.right")
                    .imageScale(.small)
            }
        }
    }
}

extension ReaderCommentsSheet {
    fileprivate var captions: [OriginRecord.ID: String] {
        ChapterSlot.captions(for: slot?.options ?? [])
    }

    fileprivate var Pills: some View {
        ScrollView(.horizontal) {
            HStack(spacing: dimensions.spacing.space8) {
                ForEach(origins) { origin in
                    Pill(origin, marker: captions[origin.id])
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space8)
        }
        .scrollIndicators(.hidden)
    }

    fileprivate func Pill(_ origin: Origin, marker: String?) -> some View {
        let active = origin.id == selected?.id

        return HStack(spacing: dimensions.spacing.space4) {
            SourceIcon(origin.icon, size: Layout.iconSize)

            Text(origin.name)
                .font(.subheadline)
                .fontWeight(active ? .semibold : .regular)

            if let marker {
                Text(marker)
                    .font(.caption)
            }
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space8)
        .foregroundStyle(active ? Palette.brandText : .secondary)
        .background(
            active ? Palette.brandSubtle : .primary.opacity(ReaderSheetStyle.tileFill),
            in: .capsule
        )
        .tappable { chosen = origin.id }
    }
}

extension ReaderCommentsSheet {
    fileprivate func Thread(_ comments: [Comment]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                    ForEach(
                        CommentThread.flatten(comments, expanded: expanded, collapsed: collapsed)
                    ) { line in
                        Node(line, proxy: proxy)
                    }

                    if next != nil {
                        Spinner()
                            .frame(maxWidth: .infinity)
                            .onAppear { Task { await load(reset: false) } }
                    }
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space16)
            }
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    fileprivate func Node(_ line: CommentThread.Line, proxy: ScrollViewProxy) -> some View {
        let stepped = min(line.depth, Layout.indentCeiling)

        Group {
            switch line.kind {
            case .comment(let comment):
                Row(comment, answering: line.depth > Layout.indentCeiling ? line.parent : nil)

            case .footer(let commentId, let withheld, let hideable):
                Footer(commentId, withheld: withheld, hideable: hideable, proxy: proxy)

            case .collapsed(let commentId, let count):
                ShowReplies(commentId, count: count)
            }
        }
        .padding(.leading, CGFloat(stepped) * Layout.indent)
        .overlay(alignment: .topLeading) {
            if line.hasChildren {
                ThreadConnector(drop: Layout.connectorDrop, reach: Layout.connectorReach)
                    .stroke(
                        .primary.opacity(ReaderSheetStyle.tileFill),
                        style: StrokeStyle(lineWidth: Layout.railWidth, lineCap: .round)
                    )
                    .padding(.top, Layout.avatarSize + Layout.connectorInset)
                    .padding(
                        .leading,
                        CGFloat(stepped) * Layout.indent + Layout.avatarSize / 2)
                    .allowsHitTesting(false)
            }
        }
    }

    fileprivate func Row(_ comment: Comment, answering: String?) -> some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Avatar(comment.author)

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                Heading(comment)

                if comment.isRemoved {
                    Text("This comment was removed.")
                        .font(.subheadline)
                        .italic()
                        .foregroundStyle(.tertiary)
                } else {
                    if let answering {
                        Text("@\(answering)")
                            .font(.subheadline)
                            .foregroundStyle(Palette.brandText)
                    }

                    Segments(comment)
                }

                Reactions(comment)
            }
        }
    }

    fileprivate func Heading(_ comment: Comment) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Text(comment.author.name)
                .font(.subheadline)
                .fontWeight(.semibold)

            if comment.isPinned {
                Badge(text: "Pinned", tone: .warning, size: .compact)
            }

            Spacer(minLength: 0)

            Text(comment.postedDate, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    fileprivate func Segments(_ comment: Comment) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            ForEach(Array(comment.body.enumerated()), id: \.offset) { index, segment in
                Segment(segment, key: "\(comment.id)-\(index)")
            }

            if comment.isEdited {
                Text("edited")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    fileprivate func Segment(_ segment: Comment.Segment, key: String) -> some View {
        if case .spoiler(let inner) = segment {
            Spoiler(inner, key: key)
        } else {
            Plain(segment)
        }
    }

    @ViewBuilder
    fileprivate func Plain(_ segment: Comment.Segment) -> some View {
        switch segment {
        case .text(let value):
            Text(value)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

        case .image(let url):
            CommentImage(url: url, height: Layout.imageHeight)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .video(let url):
            CommentVideo(url: url, height: Layout.imageHeight)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .spoiler:
            EmptyView()
        }
    }


    fileprivate func Spoiler(_ inner: [Comment.Segment], key: String) -> some View {
        let open = revealed.contains(key)

        return VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            ForEach(Array(inner.enumerated()), id: \.offset) { _, segment in
                Plain(segment)
            }
        }
        .padding(dimensions.spacing.space8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            .primary.opacity(ReaderSheetStyle.tileFill),
            in: .rect(cornerRadius: dimensions.radius.radius8)
        )
        .blur(radius: open ? 0 : Layout.spoilerRadius)
        .overlay {
            if !open {
                Text("Tap to reveal spoiler")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .tappable {
            taps += 1
            if open { revealed.remove(key) } else { revealed.insert(key) }
        }
        .animation(.settle, value: open)
    }

    fileprivate func Reactions(_ comment: Comment) -> some View {
        HStack(spacing: dimensions.spacing.space16) {
            if let likes = comment.likes {
                Reaction("hand.thumbsup", count: likes)
            }

            if let dislikes = comment.dislikes {
                Reaction("hand.thumbsdown", count: dislikes)
            }

            if comment.replyCount > 0 {
                Reaction("bubble", count: comment.replyCount)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    fileprivate func Reaction(_ icon: String, count: Int) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            Image(systemName: icon)
            Text(count.formatted())
        }
    }

    @ViewBuilder
    fileprivate func MoreReplies(_ count: Int, for commentId: String) -> some View {
        if expanding.contains(commentId) {
            Spinner()
        } else if expanded[commentId] != nil {
            LinkOut(Text("^[\(count) more reply](inflect: true)"))
        } else {
            Button {
                taps += 1
                Task { await expand(commentId) }
            } label: {
                HStack(spacing: dimensions.spacing.space4) {
                    Text("^[\(count) more reply](inflect: true)")
                    Image(systemName: "chevron.down")
                        .imageScale(.small)
                }
            }
        }
    }

    fileprivate func Footer(
        _ commentId: String,
        withheld: Int,
        hideable: Bool,
        proxy: ScrollViewProxy
    ) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            if hideable {
                Button {
                    toggle(commentId, proxy: proxy)
                } label: {
                    HStack(spacing: dimensions.spacing.space4) {
                        Text("Hide replies")
                        Image(systemName: "chevron.up")
                            .imageScale(.small)
                    }
                }

                if withheld > 0 {
                    Text("·")
                        .foregroundStyle(.secondary)
                }
            }

            if withheld > 0 {
                MoreReplies(withheld, for: commentId)
            }
        }
        .font(.subheadline)
        .padding(.leading, Layout.avatarSize + dimensions.spacing.space12)
    }

    fileprivate func ShowReplies(_ commentId: String, count: Int) -> some View {
        Button {
            toggle(commentId, proxy: nil)
        } label: {
            HStack(spacing: dimensions.spacing.space4) {
                Text("Show ^[\(count) reply](inflect: true)")
                Image(systemName: "chevron.down")
                    .imageScale(.small)
            }
        }
        .font(.subheadline)
        .padding(.leading, Layout.avatarSize + dimensions.spacing.space12)
    }

    fileprivate func toggle(_ commentId: String, proxy: ScrollViewProxy?) {
        taps += 1
        withAnimation(.settle) {
            if collapsed.contains(commentId) {
                collapsed.remove(commentId)
            } else {
                collapsed.insert(commentId)
                proxy?.scrollTo(commentId)
            }
        }
    }

    fileprivate func Avatar(_ author: Comment.Author) -> some View {
        Initials(author.name)
            .overlay {
                if let avatar = author.avatar {
                    KFAnimatedImage(avatar)
                        .placeholder { Color.clear }
                        .fade(duration: Layout.fade)
                        .configure { $0.contentMode = .scaleAspectFill }
                        .clipShape(.circle)
                }
            }
    }

    fileprivate func Initials(_ name: String) -> some View {
        Circle()
            .fill(.primary.opacity(ReaderSheetStyle.tileFill))
            .frame(width: Layout.avatarSize, height: Layout.avatarSize)
            .overlay {
                Text(name.prefix(1))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
            }
    }
}
