//
//  ReaderCommentsSheet.swift
//  aletheia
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var chosen: OriginRecord.ID?
    @State private var revealed: Set<String> = []

    @State private var comments: [Comment] = []
    @State private var next: CommentPage.Token?
    @State private var threadURL: URL?
    @State private var failure: Failure?
    @State private var isFetching = false

    @State private var loaded: OriginRecord.ID?

    @State private var expanded: [String: [Comment]] = [:]
    @State private var expanding: Set<String> = []

    private enum Layout {
        static let skeletonRows = 6
        static let avatarSize: CGFloat = 32
        static let iconSize: CGFloat = 16
        static let indent: CGFloat = 32
        static let indentCeiling = 2
        static let railWidth: CGFloat = 1
        static let connectorDrop: CGFloat = 0.9
        static let connectorReach: CGFloat = 12

        static let connectorInset: CGFloat = 8
        static let fillOpacity: Double = 0.1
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
        var icon: DeveloperToolsSupport.ImageResource? { option.sourceIcon }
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
        guard !isFetching else { return }

        if reset {
            comments = []
            next = nil
            failure = nil
            loaded = nil
            expanded = [:]
        }

        isFetching = true
        defer { isFetching = false }

        do {
            let page = try await fetch(selected.option, reset ? nil : next)
            comments += page.items
            next = page.next
            threadURL = page.threadURL
            loaded = selected.id
        } catch {
            failure = Failure(error, fallback: "Couldn't Load Comments")
        }
    }

    private func expand(_ commentId: String) async {
        guard let selected, expanded[commentId] == nil, !expanding.contains(commentId) else {
            return
        }

        expanding.insert(commentId)
        defer { expanding.remove(commentId) }

        if let replies = try? await fetchReplies(selected.option, commentId) {
            expanded[commentId] = replies
        }
    }

    var body: some View {
        NavigationStack {
            Content
                .navigationTitle("Comments")
                .navigationSubtitle(selected?.name ?? "")
                .navigationBarTitleDisplayMode(.inline)
                .containerBackground(.clear, for: .navigation)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                            .labelStyle(.iconOnly)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
        .animation(.settle, value: phase)
        .task(id: selected?.id) { await load(reset: true) }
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
            ContentUnavailableView {
                Label("No Comments Yet", systemImage: "bubble")
            } description: {
                Text("Nobody has posted on this chapter.")
            }
            .transition(.opacity)

        case .unsupported:
            ContentUnavailableView(
                "Comments Unavailable",
                systemImage: "questionmark.bubble",
                description: Text(unsupportedMessage)
            )
            .transition(.opacity)

        case .unavailable:
            ContentUnavailableView(
                "No Discussion",
                systemImage: "square.stack.3d.up.slash",
                description: Text(
                    "No source has comments for this chapter."
                )
            )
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
        ContentUnavailableView {
            Label(failure.title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again", systemImage: "arrow.clockwise") {
                    Task { await load(reset: true) }
                }
            }
        }
    }

    fileprivate func LinkOut(_ label: Text) -> some View {
        Button {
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
    fileprivate var Pills: some View {
        ScrollView(.horizontal) {
            HStack(spacing: dimensions.spacing.space8) {
                ForEach(origins) { origin in
                    Pill(origin)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space8)
        }
        .scrollIndicators(.hidden)
    }

    fileprivate func Pill(_ origin: Origin) -> some View {
        let active = origin.id == selected?.id

        return HStack(spacing: dimensions.spacing.space4) {
            SourceIcon(origin.icon)

            Text(origin.name)
                .font(.subheadline)
                .fontWeight(active ? .semibold : .regular)
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .padding(.vertical, dimensions.spacing.space8)
        .foregroundStyle(active ? Palette.brandText : .secondary)
        .background(
            active ? Palette.brandSubtle : .primary.opacity(Layout.fillOpacity),
            in: .capsule
        )
        .tappable { chosen = origin.id }
    }

    @ViewBuilder
    fileprivate func SourceIcon(_ icon: DeveloperToolsSupport.ImageResource?) -> some View {
        if let icon {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.iconSize, height: Layout.iconSize)
                .clipShape(.rect(cornerRadius: dimensions.radius.radius4))
        } else {
            RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                .fill(.primary.opacity(Layout.fillOpacity))
                .frame(width: Layout.iconSize, height: Layout.iconSize)
        }
    }
}

extension ReaderCommentsSheet {
    fileprivate func Thread(_ comments: [Comment]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: dimensions.spacing.space20) {
                ForEach(Self.flatten(comments, expanded: expanded)) { line in
                    Node(line)
                }

                if next != nil {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .onAppear { Task { await load(reset: false) } }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    fileprivate func Node(_ line: Line) -> some View {
        let stepped = min(line.depth, Layout.indentCeiling)

        Group {
            switch line.kind {
            case .comment(let comment):
                Row(comment, answering: line.depth > Layout.indentCeiling ? line.parent : nil)

            case .more(let count, let commentId):
                MoreReplies(count, for: commentId)
            }
        }
        .padding(.leading, CGFloat(stepped) * Layout.indent)
        .overlay(alignment: .topLeading) {
            if line.hasChildren {
                ThreadConnector(drop: Layout.connectorDrop, reach: Layout.connectorReach)
                    .stroke(
                        .primary.opacity(Layout.fillOpacity),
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
            .primary.opacity(Layout.fillOpacity),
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
        Group {
            if expanding.contains(commentId) {
                ProgressView()
            } else if expanded[commentId] != nil {
                LinkOut(Text("^[\(count) more reply](inflect: true)"))
            } else {
                Button {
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
        .font(.subheadline)
        .padding(.leading, Layout.avatarSize + dimensions.spacing.space12)
    }

    fileprivate func Avatar(_ author: Comment.Author) -> some View {
        Initials(author.name)
            .overlay {
                if let avatar = author.avatar {
                    KFAnimatedImage(avatar)
                        .placeholder { Color.clear }
                        .fade(duration: 0.25)
                        .configure { $0.contentMode = .scaleAspectFill }
                        .clipShape(.circle)
                }
            }
    }

    fileprivate func Initials(_ name: String) -> some View {
        Circle()
            .fill(.primary.opacity(Layout.fillOpacity))
            .frame(width: Layout.avatarSize, height: Layout.avatarSize)
            .overlay {
                Text(name.prefix(1))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
            }
    }
}

extension ReaderCommentsSheet {
    fileprivate struct Line: Identifiable {
        enum Kind {
            case comment(Comment)
            case more(count: Int, commentId: String)
        }

        let id: String
        let kind: Kind
        let depth: Int
        let parent: String?
        let hasChildren: Bool
    }

    fileprivate static func flatten(
        _ comments: [Comment],
        expanded: [String: [Comment]],
        depth: Int = 0,
        parent: String? = nil
    ) -> [Line] {
        comments.flatMap { comment -> [Line] in
            let replies = comment.replies.isEmpty ? expanded[comment.id] ?? [] : comment.replies
            let withheld = comment.replyCount - replies.count

            var lines = [
                Line(
                    id: comment.id,
                    kind: .comment(comment),
                    depth: depth,
                    parent: parent,
                    hasChildren: !replies.isEmpty || withheld > 0
                )
            ]

            lines += flatten(
                replies, expanded: expanded, depth: depth + 1, parent: comment.author.name)

            if withheld > 0 {
                lines.append(
                    Line(
                        id: "\(comment.id)-more",
                        kind: .more(count: withheld, commentId: comment.id),
                        depth: depth + 1,
                        parent: comment.author.name,
                        hasChildren: false
                    )
                )
            }

            return lines
        }
    }
}

private func previewOption(_ id: Int64, slug: String, name: String) -> ChapterSlot.Option {
    ChapterSlot.Option(
        id: ChapterRecord.ID(rawValue: id),
        originId: OriginRecord.ID(rawValue: id),
        title: "Chapter 41",
        scanlator: "Scan Group",
        language: .english,
        publishedDate: .now,
        progress: 0,
        downloaded: false,
        chapterSlug: "01M0JD8BY0VSAMDH1JS0YXKAMV",
        seriesSlug: "01J76XY7E9FNDZ1DBBM6PBJPFK",
        sourceSlug: slug,
        sourceName: name,
        sourceIcon: nil
    )
}

private struct PreviewFailure: DescribableError {
    var errorDescription: String? { "Couldn't Load Comments" }
    var failureReason: String? {
        "Source didn't respond."
    }
}

private let previewSlot = ChapterSlot(
    number: 41,
    options: [
        previewOption(1, slug: "weebcentral", name: "WeebCentral"),
        previewOption(2, slug: "mangadex", name: "MangaDex"),
        previewOption(3, slug: "mangafire", name: "MangaFire"),
    ]
)

private func previewAuthor(_ name: String) -> Comment.Author {
    Comment.Author(name: name)
}

private func previewAgo(_ interval: TimeInterval) -> Date {
    Date(timeIntervalSinceNow: -interval)
}

private let previewThread: [Comment] = [
    Comment(
        id: "1",
        author: previewAuthor("Momo"),
        body: [.text("first comment")],
        postedDate: previewAgo(3600 * 2),
        likes: 214,
        replyCount: 2,
        replies: [
            Comment(
                id: "1-1",
                author: previewAuthor("Kaz"),
                body: [.text("a reply")],
                postedDate: previewAgo(3600),
                likes: 31,
                replyCount: 1,
                replies: [
                    Comment(
                        id: "1-1-1",
                        author: previewAuthor("Rin"),
                        body: [
                            .text("reply with spoiler:"),
                            .spoiler([.text("spoiler text")]),
                        ],
                        postedDate: previewAgo(1800),
                        likes: 12,
                        replyCount: 1,
                        replies: [
                            Comment(
                                id: "1-1-1-1",
                                author: previewAuthor("Kaz"),
                                body: [.text("nested reply")],
                                postedDate: previewAgo(900),
                                likes: 4
                            )
                        ]
                    )
                ]
            )
        ],
        isPinned: true
    ),
    Comment(
        id: "2",
        author: previewAuthor("Yuu"),
        body: [
            .text("image test"),
            .image(URL(string: "https://example.invalid/reaction.gif")!),
        ],
        postedDate: previewAgo(3600 * 9),
        likes: 88,
        dislikes: 3,
        replyCount: 14,
        replies: [
            Comment(
                id: "2-1",
                author: previewAuthor("Sora"),
                body: [.text("Accurate.")],
                postedDate: previewAgo(3600 * 8),
                likes: 9
            )
        ]
    ),
    Comment(
        id: "3",
        author: previewAuthor("Deleted"),
        body: [],
        postedDate: previewAgo(86400 * 2),
        isRemoved: true
    ),
    Comment(
        id: "4",
        author: previewAuthor("Hana"),
        body: [
            .text("Long-ish comment with no replies to check the layout")
        ],
        postedDate: previewAgo(86400 * 3),
        likes: 17,
        isEdited: true
    ),
]

#Preview("Thread") {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            ReaderCommentsSheet(
                slot: previewSlot,
                isLoading: false,
                supportsComments: { _ in true },
                fetch: { _, _ in CommentPage(items: previewThread) },
                fetchReplies: { _, _ in [] }
            )
        }
}

#Preview("Unsupported") {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            ReaderCommentsSheet(
                slot: previewSlot,
                isLoading: false,
                supportsComments: { _ in false },
                fetch: { _, _ in CommentPage(items: []) },
                fetchReplies: { _, _ in [] }
            )
        }
}

#Preview("Empty") {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            ReaderCommentsSheet(
                slot: previewSlot,
                isLoading: false,
                supportsComments: { _ in true },
                fetch: { _, _ in CommentPage(items: []) },
                fetchReplies: { _, _ in [] }
            )
        }
}

#Preview("Failed") {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            ReaderCommentsSheet(
                slot: previewSlot,
                isLoading: false,
                supportsComments: { _ in true },
                fetch: { _, _ in throw PreviewFailure() },
                fetchReplies: { _, _ in [] }
            )
        }
}

#Preview("No thread") {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            ReaderCommentsSheet(
                slot: nil,
                isLoading: false,
                supportsComments: { _ in false },
                fetch: { _, _ in CommentPage(items: []) },
                fetchReplies: { _, _ in [] }
            )
        }
}
