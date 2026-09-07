//
//  SourceError.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

enum SourceError: DescribableError {
    case noPages

    case notFound

    var errorDescription: String? {
        switch self {
        case .noPages: "Nothing to Read"
        case .notFound: "No Longer Available"
        }
    }

    var failureReason: String? {
        switch self {
        case .noPages: "This chapter has no pages. Try another source for it."
        case .notFound: "This is no longer on the source."
        }
    }
}
