//
//  WeebCentralSource+Comments.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation
import SwiftSoup

private enum CommentSelector {
    static let comment = "article[id^=comment-]"

    static let reply = "article[id^=reply-]"

    static let viewMore = "article#comment-view-more-container"
    static let profile = "a[href*=/users/]"
    static let name = "span.font-semibold"
    static let time = "time[datetime]"
    static let body = "p.whitespace-pre-wrap"
    static let avatar = "picture img[src]"
    static let reactions = "section[x-data*=likes]"
    static let replies = "span[hx-get*=/replies]"

    static let sentinel = "comment-view-more-container"
}

extension WeebCentralSource: CommentingSource {
    func comments(
        seriesSlug: String,
        chapterSlug: String,
        next: CommentPage.Token?
    ) async throws -> CommentPage {
        let url = try commentsURL(chapterSlug: chapterSlug, next: next)

        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        let items = try document.select(CommentSelector.comment).compactMap(Self.comment(from:))

        let sentinel = try document.select(CommentSelector.viewMore).first()?.attr("hx-get")

        return CommentPage(
            items: items,
            next: sentinel.flatMap { $0.isEmpty ? nil : $0 },
            threadURL: descriptor.baseURL
                .appendingPathComponent("chapters")
                .appendingPathComponent(chapterSlug)
        )
    }
}

extension WeebCentralSource {
    func replies(for commentId: String) async throws -> [Comment] {
        let url =
            descriptor.baseURL
            .appendingPathComponent("comments")
            .appendingPathComponent(commentId)
            .appendingPathComponent("replies")

        let data = try await network.get(
            url: url, headers: ["Referer": descriptor.referer.absoluteString])
        let document = try SwiftSoup.parse(String(decoding: data, as: UTF8.self))

        return try document.select(CommentSelector.reply).compactMap(Self.comment(from:))
    }

    fileprivate func commentsURL(chapterSlug: String, next: CommentPage.Token?) throws -> URL {
        if let next {
            guard let url = URL(string: next) else { throw URLError(.badURL) }
            return url
        }

        var components = URLComponents(
            url: descriptor.baseURL
                .appendingPathComponent("comments")
                .appendingPathComponent("contents")
                .appendingPathComponent(chapterSlug),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            .init(name: "content_type", value: "chapter"),
            .init(name: "current_page", value: "0"),
        ]

        guard let url = components.url else { throw URLError(.badURL) }
        return url
    }

    fileprivate static func comment(from article: Element) throws -> Comment? {
        let identifier = try article.attr("id")
        guard identifier != CommentSelector.sentinel else { return nil }

        guard let id = identifier.split(separator: "-", maxSplits: 1).last, !id.isEmpty else {
            return nil
        }

        let link = try article.select(CommentSelector.profile).first()
        let name = try link?.select(CommentSelector.name).first()?.text()

        let author = Comment.Author(
            name: name?.isEmpty == false ? name! : "Deleted User",
            avatar: try article.select(CommentSelector.avatar).first().flatMap {
                URL(string: try $0.attr("src"))
            },
            profileURL: try link.flatMap { URL(string: try $0.attr("href")) }
        )

        let posted = date(from: try article.select(CommentSelector.time).first()?.attr("datetime"))

        let body = try article.select(CommentSelector.body).first().map(segments(from:)) ?? []

        return Comment(
            id: String(id),
            author: author,
            body: body,
            postedDate: posted,
            likes: try likes(in: article),
            replyCount: try replyCount(in: article)
        )
    }

    fileprivate static func replyCount(in article: Element) throws -> Int {
        guard let span = try article.select(CommentSelector.replies).first() else { return 0 }
        return Int(try span.text().prefix { $0.isNumber }) ?? 0
    }

    fileprivate static func likes(in article: Element) throws -> Int? {
        guard let section = try article.select(CommentSelector.reactions).first() else { return nil }

        let data = try section.attr("x-data")
        guard let match = data.range(of: "likes:[ ]*[0-9]+", options: .regularExpression) else {
            return nil
        }

        return Int(data[match].filter(\.isNumber))
    }

    fileprivate static func segments(from paragraph: Element) throws -> [Comment.Segment] {
        var result: [Comment.Segment] = []
        var buffer = ""

        func flush() {
            let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { result.append(.text(text)) }
            buffer = ""
        }

        for node in paragraph.getChildNodes() {
            if let text = node as? TextNode {
                buffer += text.getWholeText()
                continue
            }

            guard let element = node as? Element else { continue }

            switch element.tagName() {
            case "br":
                buffer += "\n"

            case "spoiler":
                flush()
                let inner = try element.text()
                if !inner.isEmpty { result.append(.spoiler([.text(inner)])) }

            case "img":
                flush()
                if let url = URL(string: try element.attr("src")) { result.append(.image(url)) }

            default:
                buffer += try element.text()
            }
        }

        flush()
        return result
    }
}
