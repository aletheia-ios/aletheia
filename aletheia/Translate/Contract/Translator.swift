//
//  Translator.swift
//  aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import Foundation

protocol Translator: Sendable {
    func translate(_ texts: [String], from source: Locale.Language) async throws -> [String]
}
