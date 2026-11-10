//
//  SourceError.swift
//  Aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

enum SourceError: DescribableError {
    case noPages

    case notFound

    case unreadable

    var errorDescription: String? {
        switch self {
        case .noPages: "Empty Chapter"
        case .notFound: "No Longer Available"
        case .unreadable: "Couldn't Read the Page"
        }
    }

    var failureReason: String? {
        switch self {
        case .noPages: "This chapter has no pages. Try another source for it."
        case .notFound: "The source may have removed it or moved it to a new page."
        case .unreadable: "The source got a page back but couldn't make sense of it."
        }
    }
}
