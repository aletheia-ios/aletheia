//
//  ReaderViewModel+Types.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Foundation

extension ReaderViewModel {
    struct Info: Sendable {
        let title: String
        let cover: URL?
        let referer: URL?
        let sourceSlug: String?
        let authors: String?
        let synopsis: String?
        let tags: [String]
        let classification: Classification?
        let publication: Publication?
    }

    enum PageSave: Equatable {
        case saved
        case failed(Failure)

        var title: String {
            switch self {
            case .saved: "Saved to Photos"
            case .failed(let failure): failure.title
            }
        }

        var message: String {
            switch self {
            case .saved: ""
            case .failed(let failure): failure.sentence
            }
        }
    }

    enum BookmarkOutcome: Equatable {
        case saved(PanelBookmarkRecord.ID)
        case failed
    }
}
