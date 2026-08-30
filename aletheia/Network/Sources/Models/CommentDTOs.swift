//
//  CommentDTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

struct CommentPage: Sendable, Hashable {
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

struct Comment: Identifiable, Sendable, Hashable {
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
}

extension Comment {
    struct Author: Sendable, Hashable {
        let name: String
        let avatar: URL?
        let profileURL: URL?

        init(name: String, avatar: URL? = nil, profileURL: URL? = nil) {
            self.name = name
            self.avatar = avatar
            self.profileURL = profileURL
        }
    }

    enum Segment: Sendable, Hashable {
        case text(String)
        case image(URL)

        case video(URL)

        case spoiler([Segment])
    }
}
