//
//  MangaDexSource+DTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import Foundation

extension MangaDexSource {
    struct MangaList: Decodable {
        let data: [Manga]
        let limit: Int
        let offset: Int
        let total: Int
    }

    struct MangaEnvelope: Decodable {
        let data: Manga
    }

    struct Manga: Decodable {
        let id: String
        let attributes: Attributes
        let relationships: [Relationship]

        struct Attributes: Decodable {
            let title: [String: String]
            let altTitles: [[String: String]]
            let description: [String: String]?
            let status: String?
            let contentRating: String?
            let originalLanguage: String?
            let tags: [Tag]
        }

        struct Tag: Decodable {
            let attributes: TagAttributes

            struct TagAttributes: Decodable {
                let name: [String: String]?
            }
        }
    }

    struct ChapterList: Decodable {
        let data: [Chapter]
        let total: Int
    }

    struct Chapter: Decodable {
        let id: String
        let attributes: Attributes
        let relationships: [Relationship]

        struct Attributes: Decodable {
            let title: String?
            let chapter: String?
            let translatedLanguage: String?
            let externalUrl: String?
            let publishAt: String?
        }
    }

    struct Relationship: Decodable {
        let type: String
        let attributes: Attributes?

        struct Attributes: Decodable {
            let name: String?
            let fileName: String?
        }
    }

    struct CoverList: Decodable {
        let data: [CoverArt]
    }

    struct CoverArt: Decodable {
        let attributes: Attributes

        struct Attributes: Decodable {
            let fileName: String
            let volume: String?
            let locale: String?
        }
    }

    struct AtHome: Decodable {
        let baseUrl: String
        let chapter: Chapter

        struct Chapter: Decodable {
            let hash: String
            let data: [String]
        }
    }
}
