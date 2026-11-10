//
//  SearchPage.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import Foundation

struct SearchPage<Item: Sendable>: Sendable {
    let items: [Item]

    let next: String?
}

extension SearchPage: Decodable where Item: Decodable {}
