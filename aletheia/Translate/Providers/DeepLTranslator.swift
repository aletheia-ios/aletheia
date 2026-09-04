//
//  DeepLTranslator.swift
//  aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import Foundation

struct DeepLTranslator: Translator {
    private let network: NetworkConfiguration
    private let instance: String
    private let session = UUID().uuidString

    private enum Endpoint {
        static let url = URL(string: "https://oneshot-free.www.deepl.com/v1/translate")!
        static let characters = 1500
        static let version = "26.42"
        static let build = "5443737"
        static let os = "iOS"
        static let osVersion = "26.0"
    }

    init(network: NetworkConfiguration, instance: String) {
        self.network = network
        self.instance = instance
    }

    func translate(_ texts: [String], from source: Locale.Language) async throws -> [String] {
        guard !texts.isEmpty else { return [] }

        var translated: [String] = []

        for chunk in chunked(texts) {
            translated += try await send(chunk, from: source)
        }

        return translated
    }

    private func chunked(_ texts: [String]) -> [[String]] {
        var chunks: [[String]] = []
        var current: [String] = []
        var count = 0

        for text in texts {
            if !current.isEmpty, count + text.count > Endpoint.characters {
                chunks.append(current)
                current = []
                count = 0
            }

            current.append(text)
            count += text.count
        }

        if !current.isEmpty { chunks.append(current) }

        return chunks
    }

    private func send(_ texts: [String], from source: Locale.Language) async throws -> [String] {
        guard texts.reduce(0, { $0 + $1.count }) <= Endpoint.characters else {
            throw TranslationError.tooLong
        }

        let body = Request(
            text: texts,
            targetLanguage: "en-US",
            sourceLanguage: code(for: source),
            usageType: "translate",
            application: Request.Application(
                os: Endpoint.os,
                osVersion: Endpoint.osVersion,
                appVersion: Endpoint.version,
                appBuild: Endpoint.build,
                instanceId: instance
            )
        )

        do {
            let response: Response = try await network.post(
                url: Endpoint.url, body: body, headers: headers)

            guard response.translations.count == texts.count else {
                throw TranslationError.untranslatable
            }

            return response.translations.map(\.text)
        } catch let error as TranslationError {
            throw error
        } catch {
            throw Self.reason(for: error)
        }
    }

    private var headers: [String: String] {
        [
            "Authorization": "None",
            "User-Agent": "DeepL/\(Endpoint.version) CFNetwork/3826.600.41 Darwin/25.0.0",
            "x-app-os-name": Endpoint.os,
            "x-app-os-version": Endpoint.osVersion,
            "x-app-instance-id": instance,
            "x-app-session-id": session,
        ]
    }

    private func code(for language: Locale.Language) -> String? {
        switch (language.languageCode?.identifier, language.script?.identifier) {
        case ("ja", _): "JA"
        case ("ko", _): "KO"
        case ("zh", "Hant"): "ZH-HANT"
        case ("zh", _): "ZH-HANS"
        default: nil
        }
    }

    private static func reason(for error: Error) -> TranslationError {
        guard let url = error as? URLError else { return .untranslatable }

        switch url.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return .offline
        default: return .untranslatable
        }
    }
}

extension DeepLTranslator {
    fileprivate struct Request: Encodable {
        let text: [String]
        let targetLanguage: String
        let sourceLanguage: String?
        let usageType: String
        let application: Application

        enum CodingKeys: String, CodingKey {
            case text
            case targetLanguage = "target_lang"
            case sourceLanguage = "source_lang"
            case usageType = "usage_type"
            case application = "app_information"
        }

        struct Application: Encodable {
            let os: String
            let osVersion: String
            let appVersion: String
            let appBuild: String
            let instanceId: String

            enum CodingKeys: String, CodingKey {
                case os
                case osVersion = "os_version"
                case appVersion = "app_version"
                case appBuild = "app_build"
                case instanceId = "instance_id"
            }
        }
    }

    fileprivate struct Response: Decodable {
        let translations: [Translation]

        struct Translation: Decodable {
            let text: String
        }
    }
}
