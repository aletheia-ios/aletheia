//
//  CommentThreadTests.swift
//  Tests
//
//  Created by Angelo Carasig on 5/12/2026.
//

import Foundation
import Testing

@testable import Aletheia

@Suite("CommentThread")
struct CommentThreadTests {

    @Test
    func inlineRepliesOpen() {
        let c1a = comment("c1a", author: "kaito")
        let c1 = comment("c1", author: "mirae", replyCount: 2, replies: [c1a])

        let lines = CommentThread.flatten([c1], expanded: [:], collapsed: [])

        #expect(
            lines.map(\.kind) == [
                .comment(c1),
                .comment(c1a),
                .footer(commentId: "c1", withheld: 1, hideable: true),
            ])
    }

    @Test
    func collapsedHidesSubtree() {
        let c1a = comment("c1a", author: "kaito")
        let c1 = comment("c1", author: "mirae", replyCount: 2, replies: [c1a])

        let lines = CommentThread.flatten([c1], expanded: [:], collapsed: ["c1"])

        #expect(lines.map(\.kind) == [.comment(c1), .collapsed(commentId: "c1", count: 2)])
        #expect(lines.map(\.id) == ["c1", "c1-collapsed"])
    }

    @Test
    func fetchedRepliesOpen() {
        let r1 = comment("r1", author: "kaito")
        let r2 = comment("r2", author: "aster")
        let c2 = comment("c2", author: "lune", replyCount: 3)

        let lines = CommentThread.flatten([c2], expanded: ["c2": [r1, r2]], collapsed: [])

        #expect(
            lines.map(\.kind) == [
                .comment(c2),
                .comment(r1),
                .comment(r2),
                .footer(commentId: "c2", withheld: 1, hideable: true),
            ])
    }

    @Test
    func withheldOnly() {
        let c2 = comment("c2", author: "lune", replyCount: 3)

        let lines = CommentThread.flatten([c2], expanded: [:], collapsed: ["c2"])

        #expect(
            lines.map(\.kind) == [
                .comment(c2),
                .footer(commentId: "c2", withheld: 3, hideable: false),
            ])
    }

    @Test
    func emptyFetch() {
        let c2 = comment("c2", author: "lune", replyCount: 3)

        let lines = CommentThread.flatten([c2], expanded: ["c2": []], collapsed: [])

        #expect(
            lines.map(\.kind) == [
                .comment(c2),
                .footer(commentId: "c2", withheld: 3, hideable: false),
            ])
    }

    @Test
    func undercountedReplyCount() {
        let c1a = comment("c1a", author: "kaito")
        let c1b = comment("c1b", author: "aster")
        let c1 = comment("c1", author: "mirae", replyCount: 0, replies: [c1a, c1b])

        let open = CommentThread.flatten([c1], expanded: [:], collapsed: [])
        let collapsed = CommentThread.flatten([c1], expanded: [:], collapsed: ["c1"])

        #expect(
            open.last?.kind == .footer(commentId: "c1", withheld: 0, hideable: true))
        #expect(
            collapsed.map(\.kind) == [.comment(c1), .collapsed(commentId: "c1", count: 2)])
    }

    @Test
    func nestedCollapseKept() {
        let d = comment("d", author: "rin")
        let c = comment("c", author: "sora", replyCount: 1, replies: [d])
        let b = comment("b", author: "yuki", replyCount: 1, replies: [c])
        let a = comment("a", author: "mirae", replyCount: 1, replies: [b])

        let grandchildCollapsed = CommentThread.flatten([a], expanded: [:], collapsed: ["c"])
        let rootCollapsed = CommentThread.flatten([a], expanded: [:], collapsed: ["a", "c"])
        let rootReopened = CommentThread.flatten([a], expanded: [:], collapsed: ["c"])

        #expect(grandchildCollapsed.map(\.id).contains("a"))
        #expect(grandchildCollapsed.map(\.id).contains("b"))
        #expect(grandchildCollapsed.map(\.id).contains("c"))
        #expect(grandchildCollapsed.map(\.id).contains("c-collapsed"))
        #expect(!grandchildCollapsed.map(\.id).contains("d"))

        #expect(rootCollapsed.map(\.id) == ["a", "a-collapsed"])

        #expect(rootReopened.map(\.id) == grandchildCollapsed.map(\.id))
    }

    @Test
    func unknownCollapsedIdsIgnored() {
        let c1a = comment("c1a", author: "kaito")
        let c1 = comment("c1", author: "mirae", replyCount: 2, replies: [c1a])
        let c2 = comment("c2", author: "lune")

        let plain = CommentThread.flatten([c1, c2], expanded: [:], collapsed: [])
        let stale = CommentThread.flatten([c1, c2], expanded: [:], collapsed: ["gone", "c2"])

        #expect(stale == plain)
    }

    @Test
    func depthAndParent() {
        let c1a = comment("c1a", author: "kaito")
        let c1 = comment("c1", author: "mirae", replyCount: 2, replies: [c1a])

        let lines = CommentThread.flatten([c1], expanded: [:], collapsed: [])

        #expect(lines.map(\.depth) == [0, 1, 1])
        #expect(lines.map(\.parent) == [nil, "mirae", "mirae"])
        #expect(lines.map(\.hasChildren) == [true, false, false])
    }

    private func comment(
        _ id: String,
        author: String,
        replyCount: Int = 0,
        replies: [Aletheia.Comment] = []
    ) -> Aletheia.Comment {
        Aletheia.Comment(
            id: id,
            author: .init(name: author),
            body: [.text(id)],
            postedDate: .distantPast,
            replyCount: replyCount,
            replies: replies)
    }
}
