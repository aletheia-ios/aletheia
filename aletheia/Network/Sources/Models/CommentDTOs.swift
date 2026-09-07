//
//  CommentDTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

struct CommentPage: Codable, Sendable, Hashable {
    typealias Token = String

    let items: [Comment]
    let next: Token?
    let threadURL: URL?

    init(items: [Comment], next: Token? = nil, threadURL: URL? = nil) {
        self.items = items
        self.next = next
        self.threadURL = threadURL
    }
}

struct Comment: Codable, Identifiable, Sendable, Hashable {
    let id: String
    let author: Author
    let body: [Segment]

    let postedDate: Date

    let likes: Int?
    let dislikes: Int?

    let replyCount: Int

    let replies: [Comment]
    let isPinned: Bool
    let isEdited: Bool
    let isRemoved: Bool

    init(
        id: String,
        author: Author,
        body: [Segment],
        postedDate: Date,
        likes: Int? = nil,
        dislikes: Int? = nil,
        replyCount: Int = 0,
        replies: [Comment] = [],
        isPinned: Bool = false,
        isEdited: Bool = false,
        isRemoved: Bool = false
    ) {
        self.id = id
        self.author = author
        self.body = body
        self.postedDate = postedDate
        self.likes = likes
        self.dislikes = dislikes
        self.replyCount = replyCount
        self.replies = replies
        self.isPinned = isPinned
        self.isEdited = isEdited
        self.isRemoved = isRemoved
    }

    private enum CodingKeys: String, CodingKey {
        case id, author, body, postedDate, likes, dislikes, replyCount, replies
        case isPinned, isEdited, isRemoved
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        author = try container.decode(Author.self, forKey: .author)
        body = try container.decode([Segment].self, forKey: .body)
        postedDate = Date(
            timeIntervalSince1970: try container.decode(Double.self, forKey: .postedDate) / 1000)
        likes = try container.decodeIfPresent(Int.self, forKey: .likes)
        dislikes = try container.decodeIfPresent(Int.self, forKey: .dislikes)
        replyCount = try container.decodeIfPresent(Int.self, forKey: .replyCount) ?? 0
        replies = try container.decodeIfPresent([Comment].self, forKey: .replies) ?? []
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        isEdited = try container.decodeIfPresent(Bool.self, forKey: .isEdited) ?? false
        isRemoved = try container.decodeIfPresent(Bool.self, forKey: .isRemoved) ?? false
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(author, forKey: .author)
        try container.encode(body, forKey: .body)
        try container.encode(postedDate.timeIntervalSince1970 * 1000, forKey: .postedDate)
        try container.encode(likes, forKey: .likes)
        try container.encode(dislikes, forKey: .dislikes)
        try container.encode(replyCount, forKey: .replyCount)
        try container.encode(replies, forKey: .replies)
        try container.encode(isPinned, forKey: .isPinned)
        try container.encode(isEdited, forKey: .isEdited)
        try container.encode(isRemoved, forKey: .isRemoved)
    }
}

extension Comment {
    struct Author: Codable, Sendable, Hashable {
        let name: String
        let avatar: URL?
        let profileURL: URL?

        init(name: String, avatar: URL? = nil, profileURL: URL? = nil) {
            self.name = name
            self.avatar = avatar
            self.profileURL = profileURL
        }
    }

    indirect enum Segment: Codable, Sendable, Hashable {
        case text(String)
        case image(URL)
        case video(URL)
        case spoiler([Segment])

        private enum CodingKeys: String, CodingKey {
            case kind, text, url, segments
        }

        private enum Kind: String, Codable {
            case text, image, video, spoiler
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch try container.decode(Kind.self, forKey: .kind) {
            case .text:
                self = .text(try container.decode(String.self, forKey: .text))
            case .image:
                self = .image(try container.decode(URL.self, forKey: .url))
            case .video:
                self = .video(try container.decode(URL.self, forKey: .url))
            case .spoiler:
                self = .spoiler(try container.decode([Segment].self, forKey: .segments))
            }
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .text(let value):
                try container.encode(Kind.text, forKey: .kind)
                try container.encode(value, forKey: .text)
            case .image(let url):
                try container.encode(Kind.image, forKey: .kind)
                try container.encode(url, forKey: .url)
            case .video(let url):
                try container.encode(Kind.video, forKey: .kind)
                try container.encode(url, forKey: .url)
            case .spoiler(let segments):
                try container.encode(Kind.spoiler, forKey: .kind)
                try container.encode(segments, forKey: .segments)
            }
        }
    }
}
