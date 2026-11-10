//
//  MetadataOutcome.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import Foundation

enum MetadataOutcome: Equatable, Sendable {
    case updated
    case unchanged
    case failed(String)
    case cancelled
}
