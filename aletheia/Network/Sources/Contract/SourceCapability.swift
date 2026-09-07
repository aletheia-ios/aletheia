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
        case .authentication: "Signs you in"
        case .comments: "Shows comments"
        case .replies: "Loads replies"
        case .revalidation: "Checks for new chapters cheaply"
        case .challengeOverride: "Solves its own site checks"
        case .signedPing: "Reports its own health"
        }
    }

    var detail: String {
        switch self {
        case .authentication:
            "Opens the site in a web view so you can sign in. Aletheia never sees your password."
        case .comments: "Reader comments appear alongside chapters."
        case .replies: "Comment threads can be expanded."
        case .revalidation: "Asks whether anything changed before refetching a chapter list."
        case .challengeOverride: "Decides for itself when the site is asking it to prove it's real."
        case .signedPing: "Answers the status dot on the Sources tab."
        }
    }
}
