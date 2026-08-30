//
//  NHentaiSource+DTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 8/8/2026.
//

import Foundation

extension NHentaiSource {
    struct SearchResponse: Decodable {
        let result: [SearchItem]
        let numPages: Int

        enum CodingKeys: String, CodingKey {
            case result
            case numPages = "num_pages"
        }
    }

    struct SearchItem: Decodable {
        let id: Int
        let englishTitle: String?
        let japaneseTitle: String?
        let thumbnail: String
        let tagIDs: [Int]?

        enum CodingKeys: String, CodingKey {
            case id, thumbnail
            case englishTitle = "english_title"
            case japaneseTitle = "japanese_title"
            case tagIDs = "tag_ids"
        }
    }

    struct Gallery: Decodable {
        let id: Int
        let title: Title
        let cover: Image?
        let tags: [Tag]
        let uploadDate: Int?
        let pages: [Page]?

        enum CodingKeys: String, CodingKey {
            case id, title, cover, tags, pages
            case uploadDate = "upload_date"
        }
    }

    struct Archived: Decodable {
        let id: Int
        let mediaId: String?
        let title: Title
        let tags: [Tag]

        enum CodingKeys: String, CodingKey {
            case id, title, tags
            case mediaId = "media_id"
        }
    }

    struct Title: Decodable {
        let english: String?
        let japanese: String?
        let pretty: String?
    }

    struct Tag: Decodable {
        let type: String
        let name: String
    }

    struct Image: Decodable {
        let path: String
    }

    struct Page: Decodable {
        let number: Int
        let path: String
        let width: Int
        let height: Int
    }
}
