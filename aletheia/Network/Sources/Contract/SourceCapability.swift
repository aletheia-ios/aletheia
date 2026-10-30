//
//  SourceCapability.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Foundation

enum SourceCapability: String, Codable, Sendable, Hashable, CaseIterable {
    case authentication
    case comments
    case replies
    case revalidation
    case challengeOverride
    case signedPing
}

extension SourceService {
    var capabilities: Set<SourceCapability> {
        var set: Set<SourceCapability> = []
        if self is any AuthenticatingSource { set.insert(.authentication) }
        if self is any CommentingSource { set.formUnion([.comments, .replies]) }
        if self is any RevalidatingSource { set.insert(.revalidation) }
        return set
    }
}

extension SourceCapability {
    static let listed: [SourceCapability] = [
        .authentication, .comments, .revalidation, .challengeOverride,
    ]

    var glyph: String {
        switch self {
        case .authentication: "person.badge.key"
        case .comments, .replies: "bubble.left.and.bubble.right"
        case .revalidation: "arrow.trianglehead.2.clockwise"
        case .challengeOverride: "shield.lefthalf.filled"
        case .signedPing: "wave.3.right"
        }
    }

    var title: String {
        switch self {
        case .authentication: "Sign-in"
        case .comments: "Comments"
        case .replies: "Replies"
        case .revalidation: "Faster update checks"
        case .challengeOverride: "Site verification"
        case .signedPing: "Status dot"
        }
    }

    var detail: String {
        switch self {
        case .authentication:
            "Sign in on the site's own page. Your password never reaches Aletheia."
        case .comments: "Read what others wrote under a chapter, including replies."
        case .replies: "Open the replies under a comment."
        case .revalidation: "Skips downloading a chapter list again when nothing changed."
        case .challengeOverride: "Handles the site's \"are you human\" checks."
        case .signedPing: "Shows whether this source is up, in the Sources tab."
        }
    }
}
