//
//  AtsumaruSource+Responses.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension AtsumaruSource {
    struct Documents<Document: Decodable & Sendable>: Decodable, Sendable {
        let found: Int
        let hits: [Hit]

        struct Hit: Decodable, Sendable {
            let document: Document
        }
    }

    struct Stub: Decodable, Sendable {
        let id: String
        let title: String
        let poster: String?
        let posterSmall: String?
        let posterMedium: String?
        let mbContentRating: String?
        let isAdult: Bool?
    }

    struct HomeShelf: Decodable, Sendable {
        let items: [Item]

        struct Item: Decodable, Sendable {
            let id: String
            let title: String
            let image: String?
            let mediumImage: String?
            let isAdult: Bool?
            let medium: String?
        }
    }

    struct Detail: Decodable, Sendable {
        let id: String
        let title: String
        let otherNames: [String]?
        let synopsis: String?
        let poster: String?
        let posterMedium: String?
        let status: String?
        let isAdult: Bool?
        let mbContentRating: String?
        let tags: [String]?
        let authors: [String]?
    }

    struct ChapterList: Decodable, Sendable {
        let chapters: [Chapter]

        struct Chapter: Decodable, Sendable {
            let id: String
            let scanlationMangaId: String?
            let title: String?
            let number: Double?
            let createdAt: Double?
        }
    }

    struct MangaPage: Decodable, Sendable {
        let mangaPage: Page

        struct Page: Decodable, Sendable {
            let scanlators: [Scanlator]
            let authors: [Author]?
        }

        struct Scanlator: Decodable, Sendable {
            let id: String
            let name: String
        }

        struct Author: Decodable, Sendable {
            let name: String
        }
    }

    struct ReadChapter: Decodable, Sendable {
        let readChapter: Chapter

        struct Chapter: Decodable, Sendable {
            let pages: [Page]
        }

        struct Page: Decodable, Sendable {
            let image: String?
            let number: Int
            let width: Int?
            let height: Int?
        }
    }
}
