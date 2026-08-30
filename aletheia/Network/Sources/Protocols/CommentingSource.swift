//
//  CommentingSource.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import Foundation

protocol CommentingSource: SourceService {
    func comments(
        seriesSlug: String,
        chapterSlug: String,
        next: CommentPage.Token?
    ) async throws -> CommentPage

    func replies(for commentId: String) async throws -> [Comment]
}

extension CommentingSource {
    func replies(for commentId: String) async throws -> [Comment] { [] }
}
