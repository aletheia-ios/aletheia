//
//  AtsumaruSource+Comments.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

extension AtsumaruSource: CommentingSource {
    static let commentDepth = 6

    func comments(
        seriesSlug: String,
        chapterSlug: String,
        next: CommentPage.Token?
    ) async throws -> CommentPage {
        let url: URL

        if let next {
            guard let resumed = URL(string: next) else { throw URLError(.badURL) }
            url = resumed
        } else {
            let section: CommentSection = try await fetch(
                Self.api(
                    "comments/commentSections/getCommentSection",
                    [.init(name: "chapterId", value: chapterSlug)]))

            url = Self.threads(sectionId: section.section.id, cursor: nil)
        }

        let response: CommentThreads = try await fetch(url)

        return CommentPage(
            items: response.comments.map(Self.comment(from:)),
            next: Self.token(after: response.nextCursor, from: url),
            threadURL: URL(string: "https://atsu.moe/read/\(seriesSlug)/\(chapterSlug)")
        )
    }
}

extension AtsumaruSource {
    struct CommentSection: Decodable, Sendable {
        let section: Section

        struct Section: Decodable, Sendable {
            let id: String
        }
    }

    struct CommentThreads: Decodable, Sendable {
        let comments: [Node]
        let nextCursor: String?

        struct Node: Decodable, Sendable {
            let id: String
            let content: String
            let createdAt: Double
            let editedAt: Double?
            let removed: Bool
            let removedByAuthor: Bool
            let pinned: Bool
            let score: Int
            let spoiler: Bool
            let replies: [Node]
            let user: User?

            struct User: Decodable, Sendable {
                let usernameSlug: String?
                let usernameDisplay: String?
                let pfp: String?
            }
        }
    }

    fileprivate static func threads(sectionId: String, cursor: String?) -> URL {
        var items: [URLQueryItem] = [
            .init(name: "sectionId", value: sectionId),
            .init(name: "maxDepth", value: String(commentDepth)),
            .init(name: "sort", value: "hot"),
        ]

        if let cursor { items.append(.init(name: "cursor", value: cursor)) }

        return api("comments/v2/threads", items)
    }

    fileprivate static func token(after cursor: String?, from url: URL) -> CommentPage.Token? {
        guard
            let cursor,
            let sectionId = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?
                .first(where: { $0.name == "sectionId" })?
                .value
        else { return nil }

        return threads(sectionId: sectionId, cursor: cursor).absoluteString
    }

    fileprivate static func comment(from node: CommentThreads.Node) -> Comment {
        let body = segments(from: node.content)

        return Comment(
            id: node.id,
            author: author(from: node.user),
            body: node.spoiler ? [.spoiler(body)] : body,
            postedDate: Date(timeIntervalSince1970: node.createdAt / 1000),
            likes: node.score,

            replyCount: node.replies.count,

            replies: node.replies.map(comment(from:)),
            isPinned: node.pinned,
            isEdited: node.editedAt != nil,
            isRemoved: node.removed || node.removedByAuthor
        )
    }

    fileprivate static func author(from user: CommentThreads.Node.User?) -> Comment.Author {
        Comment.Author(
            name: user?.usernameDisplay ?? user?.usernameSlug ?? "Deleted User",
            avatar: asset(user?.pfp)
        )
    }

    fileprivate static func embed(_ url: URL) -> Comment.Segment {
        ["mp4", "webm", "mov", "m4v"].contains(url.pathExtension.lowercased())
            ? .video(url)
            : .image(url)
    }

    fileprivate static func segments(from content: String) -> [Comment.Segment] {
        var result: [Comment.Segment] = []
        var rest = Substring(content)

        func flush(_ text: Substring) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result.append(.text(trimmed)) }
        }

        while let open = rest.range(of: "![") {
            guard
                let separator = rest.range(of: "](", range: open.upperBound..<rest.endIndex),
                let close = rest.range(of: ")", range: separator.upperBound..<rest.endIndex)
            else { break }

            flush(rest[rest.startIndex..<open.lowerBound])

            if let url = asset(String(rest[separator.upperBound..<close.lowerBound])) {
                result.append(embed(url))
            }

            rest = rest[close.upperBound...]
        }

        flush(rest)
        return result
    }
}
