//
//  CommentThread.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/12/2026.
//

import Foundation

enum CommentThread {
    struct Line: Identifiable, Equatable {
        enum Kind: Equatable {
            case comment(Comment)
            case footer(commentId: String, withheld: Int, hideable: Bool)
            case collapsed(commentId: String, count: Int)
        }

        let id: String
        let kind: Kind
        let depth: Int
        let parent: String?
        let hasChildren: Bool
    }

    static func flatten(
        _ comments: [Comment],
        expanded: [String: [Comment]],
        collapsed: Set<String>
    ) -> [Line] {
        flatten(comments, expanded: expanded, collapsed: collapsed, depth: 0, parent: nil)
    }

    private static func flatten(
        _ comments: [Comment],
        expanded: [String: [Comment]],
        collapsed: Set<String>,
        depth: Int,
        parent: String?
    ) -> [Line] {
        comments.flatMap { comment -> [Line] in
            let replies = comment.replies.isEmpty ? expanded[comment.id] ?? [] : comment.replies
            let withheld = max(0, comment.replyCount - replies.count)

            var lines = [
                Line(
                    id: comment.id,
                    kind: .comment(comment),
                    depth: depth,
                    parent: parent,
                    hasChildren: !replies.isEmpty || withheld > 0
                )
            ]

            if collapsed.contains(comment.id) && !replies.isEmpty {
                lines.append(
                    Line(
                        id: "\(comment.id)-collapsed",
                        kind: .collapsed(commentId: comment.id, count: replies.count + withheld),
                        depth: depth + 1,
                        parent: comment.author.name,
                        hasChildren: false
                    )
                )
                return lines
            }

            if !replies.isEmpty {
                lines += flatten(
                    replies,
                    expanded: expanded,
                    collapsed: collapsed,
                    depth: depth + 1,
                    parent: comment.author.name
                )
                lines.append(footer(comment, withheld: withheld, hideable: true, depth: depth))
            } else if withheld > 0 {
                lines.append(footer(comment, withheld: withheld, hideable: false, depth: depth))
            }

            return lines
        }
    }

    private static func footer(
        _ comment: Comment,
        withheld: Int,
        hideable: Bool,
        depth: Int
    ) -> Line {
        Line(
            id: "\(comment.id)-footer",
            kind: .footer(commentId: comment.id, withheld: withheld, hideable: hideable),
            depth: depth + 1,
            parent: comment.author.name,
            hasChildren: false
        )
    }
}
