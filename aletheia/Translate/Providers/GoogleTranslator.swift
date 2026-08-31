//
//  GoogleTranslator.swift
//  aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import Foundation

struct GoogleTranslator: Translator {
    private let network: NetworkConfiguration

    private enum Endpoint {
        static let host = "clients5.google.com"
        static let path = "/translate_a/t"
        static let client = "dict-chrome-ex"
    }

    init(network: NetworkConfiguration) {
        self.network = network
    }

    func translate(_ texts: [String], from source: Locale.Language) async throws -> [String] {
        guard !texts.isEmpty else { return [] }

        var components = URLComponents()
        components.scheme = "https"
        components.host = Endpoint.host
        components.path = Endpoint.path
        components.queryItems =
            [
                URLQueryItem(name: "client", value: Endpoint.client),
                URLQueryItem(name: "sl", value: code(for: source)),
                URLQueryItem(name: "tl", value: "en"),
            ] + texts.map { URLQueryItem(name: "q", value: $0) }

        guard let url = components.url else { throw TranslationError.untranslatable }

        do {
            let translated: [String] = try await network.get(url: url, headers: nil)

            guard translated.count == texts.count else { throw TranslationError.untranslatable }

            return translated
        } catch let error as TranslationError {
            throw error
        } catch {
            throw Self.reason(for: error)
        }
    }

    private func code(for language: Locale.Language) -> String {
        switch (language.languageCode?.identifier, language.script?.identifier) {
        case ("zh", "Hant"): "zh-TW"
        case ("zh", _): "zh-CN"
        default: language.languageCode?.identifier ?? "auto"
        }
    }

    private static func reason(for error: Error) -> TranslationError {
        guard let url = error as? URLError else { return .throttled }

        switch url.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return .offline
        default: return .untranslatable
        }
    }
}
