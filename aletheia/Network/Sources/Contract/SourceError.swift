//
//  SourceError.swift
//  aletheia
//
//  Created by Angelo Carasig on 14/8/2026.
//

import Foundation

enum SourceError: DescribableError {
    case noPages

    var errorDescription: String? {
        switch self {
        case .noPages: "Nothing to Read"
        }
    }

    var failureReason: String? {
        switch self {
        case .noPages: "This chapter has no pages. Try another source for it."
        }
    }
}
