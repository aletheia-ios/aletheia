//
//  MangaBallSource+DTOs.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    struct SearchResponse: Decodable {
        let data: [Item]
        let pagination: Pagination

        struct Item: Decodable {
            let id: String
            let name: String
            let cover: String?
            let adult: Bool?

            enum CodingKeys: String, CodingKey {
                case id = "_id"
                case name
                case cover
                case adult = "isAdult"
            }
        }

        struct Pagination: Decodable {
            let currentPage: Int
            let lastPage: Int

            enum CodingKeys: String, CodingKey {
                case currentPage = "current_page"
                case lastPage = "last_page"
            }
        }
    }

    struct ChapterListing: Decodable {
        let chapters: [Chapter]

        enum CodingKeys: String, CodingKey {
            case chapters = "ALL_CHAPTERS"
        }
    }

    struct Chapter: Decodable {
        let number: Double?
        let translations: [Translation]

        enum CodingKeys: String, CodingKey {
            case number = "number_float"
            case translations
        }
    }

    struct Translation: Decodable {
        let id: String
        let name: String?
        let language: String?
        let group: Group?
        let date: String?

        struct Group: Decodable {
            let id: String?
            let name: String?

            enum CodingKeys: String, CodingKey {
                case id = "_id"
                case name
            }
        }
    }
}
