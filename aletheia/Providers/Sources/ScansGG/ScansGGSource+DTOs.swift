//
//  ScansGGSource+DTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension ScansGGSource {
    struct Envelope<Model: Decodable & Sendable>: Decodable, Sendable {
        let data: Model
    }

    struct SeriesDTO: Decodable, Sendable {
        let id: Int
        let title: String
        let cover: String?
        let summary: String?
        let type: Int?
        let status: Int?
        let contentRating: Int?
        let tags: [Int]
        let author: [String]?
        let artist: [String]?
        let alternativeTitles: [AltTitleDTO]?

        private enum CodingKeys: String, CodingKey {
            case id, title, cover, summary, type, status, tags, author, artist
            case contentRating = "content_rating"
            case alternativeTitles = "alternative_titles"
        }
    }

    struct AltTitleDTO: Decodable, Sendable {
        let title: String
    }

    struct ChapterDTO: Decodable, Sendable {
        let id: Int
        let groupID: Int?
        let number: Double?
        let title: String?
        let language: String?
        let createdAt: String?

        private enum CodingKeys: String, CodingKey {
            case id, number, title, language
            case groupID = "group_id"
            case createdAt = "created_at"
        }
    }

    struct GroupDTO: Decodable, Sendable {
        let id: Int
        let title: String
    }

    struct NavigationDTO: Decodable, Sendable {
        let chapter: ChapterContentDTO
    }

    struct ChapterContentDTO: Decodable, Sendable {
        let pages: [PageDTO]
    }

    struct PageDTO: Decodable, Sendable {
        let position: Int
        let path: String
    }
}
