//
//  MyAnimeListService.swift
//  aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

struct MyAnimeListService: TrackerService, BulkListingTracker {
    let tracker: Tracker = .myAnimeList

    private let network: NetworkConfiguration

    init(network: NetworkConfiguration) {
        self.network = network
    }

    private static let fields = [
        "id", "title", "main_picture", "num_chapters", "status", "start_date",
        "nsfw", "synopsis", "media_type", "authors{first_name,last_name}",
        "alternative_titles", "genres",
        "my_list_status{status,score,num_chapters_read,start_date}",
    ].joined(separator: ",")

    // MARK: Viewer

    func viewer(token: String) async throws -> TrackerViewer {
        let user: User = try await get("/users/@me", token: token)
        let entries = try? await list(token: token)
        return TrackerViewer(
            name: user.name,
            avatar: user.picture.flatMap(URL.init(string:)),
            scoreFormat: .point10,
            stats: entries.map(TrackerStats.init)
        )
    }

    // MARK: Search

    func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate] {
        let trimmed = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        guard trimmed.count >= 3 else { return [] }

        let page: Page<Node> = try await get(
            "/manga",
            token: token,
            query: [
                "q": trimmed,
                "limit": "50",
                "fields": Self.fields,
                "nsfw": adult ? "true" : "false",
            ]
        )

        return page.data.map { node in
            let manga = node.node
            return TrackerCandidate(
                id: manga.id,
                title: manga.preferred,
                cover: manga.main_picture?.large.flatMap(URL.init(string:)),
                year: manga.year,
                totalChapters: manga.chapters,
                status: manga.publication,
                adult: manga.nsfw == "black",
                authors: manga.credits,
                synopsis: manga.summary,
                format: manga.shape
            )
        }
    }

    // MARK: Entry

    func entry(remoteId: Int64, token: String) async throws -> TrackerEntry {
        let manga: Manga = try await get(
            "/manga/\(remoteId)",
            token: token,
            query: ["fields": Self.fields]
        )
        return manga.entry
    }

    // MARK: List

    func list(token: String) async throws -> [TrackerListEntry] {
        var request = try make(
            "/users/@me/mangalist",
            token: token,
            query: [
                "fields": "id,title,alternative_titles,main_picture,num_chapters",
                "nsfw": "true",
                "limit": "1000",
            ]
        )
        request.httpMethod = "GET"

        var entries: [TrackerListEntry] = []

        while true {
            let page: ListPage = try await decode(request)
            entries.append(
                contentsOf: page.data.map { item in
                    TrackerListEntry(
                        remoteId: item.node.id,
                        title: item.node.preferred,
                        cover: item.node.main_picture?.large.flatMap(URL.init(string:)),
                        totalChapters: item.node.chapters,
                        progress: item.list_status?.num_chapters_read ?? 0,
                        status: item.list_status?.status,
                        adult: item.node.nsfw == "black",
                        score: item.list_status?.score.flatMap {
                            $0 > 0 ? ScoreFormat.raw(fromMal: $0) : nil
                        }
                    )
                })

            guard let next = page.paging?.next, let url = URL(string: next) else { break }
            request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue(Constants.Trackers.userAgent, forHTTPHeaderField: "User-Agent")
        }

        return entries
    }

    // MARK: Write

    func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry {
        var fields: [String: String] = [:]
        if let progress = update.progress { fields["num_chapters_read"] = String(progress) }
        if let status = update.status { fields["status"] = status.mal }
        if let score = update.score { fields["score"] = String(ScoreFormat.mal(from: score)) }
        if let startDate = update.startDate {
            fields["start_date"] = Self.dateFormatter.string(from: startDate)
        }

        guard !fields.isEmpty else {
            return try await entry(remoteId: update.remoteId, token: token)
        }

        let status: ListStatus = try await patch(
            "/manga/\(update.remoteId)/my_list_status",
            fields: fields,
            token: token
        )

        var entry = try await entry(remoteId: update.remoteId, token: token)
        entry.status = status.status.flatMap(Status.init(mal:))
        entry.progress = status.num_chapters_read ?? entry.progress
        entry.score = status.score.flatMap { $0 > 0 ? ScoreFormat.raw(fromMal: $0) : nil }
        return entry
    }

    func delete(_ entry: TrackerEntry, token: String) async throws {
        var request = try make("/manga/\(entry.remoteId)/my_list_status", token: token)
        request.httpMethod = "DELETE"

        let (_, response) = try await send(request)
        guard (200...299).contains(response.statusCode) || response.statusCode == 404 else {
            throw Self.failure(status: response.statusCode)
        }
    }

    // MARK: Transport

    private func get<Response: Decodable>(
        _ path: String,
        token: String,
        query: [String: String] = [:]
    ) async throws -> Response {
        var request = try make(path, token: token, query: query)
        request.httpMethod = "GET"
        return try await decode(request)
    }

    private func patch<Response: Decodable>(
        _ path: String,
        fields: [String: String],
        token: String
    ) async throws -> Response {
        var request = try make(path, token: token)
        request.httpMethod = "PATCH"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.form(fields).data(using: .utf8)
        return try await decode(request)
    }

    private func make(_ path: String, token: String, query: [String: String] = [:]) throws
        -> URLRequest
    {
        guard
            var components = URLComponents(
                url: Constants.Trackers.malAPI.appending(path: path),
                resolvingAgainstBaseURL: false
            )
        else { throw TrackerError.unavailable }

        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }

        guard let url = components.url else { throw TrackerError.unavailable }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(Constants.Trackers.userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    private func decode<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await send(request)

        guard (200...299).contains(response.statusCode) else {
            throw Self.failure(status: response.statusCode, body: data)
        }

        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            TrackerLog.undecodable(
                tracker,
                Self.path(of: request),
                expected: Response.self,
                error: error,
                body: data
            )
            throw TrackerError.unavailable
        }
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let method = request.httpMethod ?? "GET"
        let path = Self.path(of: request)

        TrackerLog.sent(tracker, method, path)

        do {
            let (data, response) = try await network.send(request)
            TrackerLog.received(
                tracker, method, path, status: response.statusCode, bytes: data.count)
            return (data, response)
        } catch is CancellationError {
            throw TrackerError.cancelled
        } catch NetworkError.cancelled {
            throw TrackerError.cancelled
        } catch NetworkError.offline {
            TrackerLog.unreachable(tracker, method, path, NetworkError.offline)
            throw TrackerError.offline
        } catch {
            TrackerLog.unreachable(tracker, method, path, error)
            throw TrackerError.unavailable
        }
    }

    private static func path(of request: URLRequest) -> String {
        guard let url = request.url else { return "?" }
        return url.path() + (url.query().map { "?\($0)" } ?? "")
    }

    private static func failure(status: Int, body: Data? = nil) -> TrackerError {
        switch status {
        case 401: .reauthenticationRequired
        case 403, 504: .throttled(retryAfter: nil)
        case 404: .notFound
        case 400:
            body.flatMap { String(data: $0, encoding: .utf8) }?.contains("invalid_content") == true
                ? .rejected(
                    "This series is still pending approval on MyAnimeList and cannot be added.")
                : .rejected("MyAnimeList refused the change.")
        default: .unavailable
        }
    }

    private static func form(_ fields: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")

        return
            fields
            .map { key, value in
                "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
            }
            .joined(separator: "&")
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

// MARK: - Wire

private struct User: Decodable {
    let name: String
    let picture: String?
}

private struct Page<Item: Decodable>: Decodable {
    let data: [Item]
}

private struct Node: Decodable {
    let node: Manga
}

private struct ListPage: Decodable {
    let data: [ListNode]
    let paging: Paging?

    struct Paging: Decodable { let next: String? }
}

private struct ListNode: Decodable {
    let node: Manga
    let list_status: ListStatus?
}

private struct Manga: Decodable {
    let id: Int64
    let title: String
    let main_picture: Picture?
    let num_chapters: Int?
    let status: String?
    let start_date: String?
    let nsfw: String?
    let media_type: String?
    let synopsis: String?
    let authors: [Author]?
    let my_list_status: ListStatus?
    let alternative_titles: Alternatives?
    let genres: [Genre]?

    struct Picture: Decodable { let large: String? }
    struct Genre: Decodable { let name: String }

    struct Alternatives: Decodable {
        let synonyms: [String]?
        let en: String?
        let ja: String?
    }

    struct Author: Decodable {
        let node: Person?
        let role: String?

        struct Person: Decodable {
            let first_name: String?
            let last_name: String?
        }

        var name: String? {
            let parts = [node?.first_name, node?.last_name]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
    }

    var credits: String? {
        let names = (authors ?? []).prefix(2).compactMap(\.name)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    var shape: String? {
        switch media_type {
        case "manga", nil: nil
        case "one_shot": "One-shot"
        case "light_novel": "Light Novel"
        case "novel": "Novel"
        case let other: other?.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    var summary: String? {
        guard let synopsis, !synopsis.isEmpty else { return nil }
        return synopsis
    }

    var chapters: Int? {
        guard let num_chapters, num_chapters > 0 else { return nil }
        return num_chapters
    }

    var year: Int? {
        start_date.flatMap { Int($0.prefix(4)) }
    }

    var publication: Publication {
        switch status {
        case "currently_publishing": .Ongoing
        case "finished": .Completed
        case "on_hiatus": .Hiatus
        case "discontinued": .Cancelled
        default: .Unknown
        }
    }

    var rating: Classification {
        let names = Set((genres ?? []).map(\.name))
        if nsfw == "black" || names.contains("Hentai") || names.contains("Erotica") {
            return .Explicit
        }
        if nsfw == "gray" || names.contains("Ecchi") { return .Suggestive }
        return .Unknown
    }

    var preferred: String {
        TitleLanguage.preferred([
            .init(value: alternative_titles?.en ?? "", language: "en"),
            .init(value: title, language: nil),
        ]) ?? title
    }

    var pool: [String] {
        var seen = Set<String>()
        let all =
            [title, alternative_titles?.en, alternative_titles?.ja]
            .compactMap { $0 } + (alternative_titles?.synonyms ?? [])
        return all.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    var entry: TrackerEntry {
        TrackerEntry(
            remoteId: id,
            title: preferred,
            totalChapters: chapters,
            cover: main_picture?.large.flatMap(URL.init(string:)),
            year: year,
            authors: credits,
            synopsis: summary,
            format: shape,
            publication: publication,
            adult: nsfw == "black",
            titles: pool,
            covers: [main_picture?.large.flatMap(URL.init(string:))].compactMap { $0 },
            tags: (genres ?? []).map(\.name),
            classification: rating,
            entryId: my_list_status == nil ? nil : id,
            status: my_list_status?.status.flatMap(Status.init(mal:)),
            progress: my_list_status?.num_chapters_read ?? 0,
            score: my_list_status?.score.flatMap { $0 > 0 ? ScoreFormat.raw(fromMal: $0) : nil }
        )
    }
}

private struct ListStatus: Decodable {
    let status: String?
    let score: Int?
    let num_chapters_read: Int?
}

// MARK: - Mapping

extension Status {
    init?(mal raw: String) {
        switch raw {
        case "reading": self = .reading
        case "plan_to_read": self = .planning
        case "completed": self = .completed
        case "dropped": self = .dropped
        case "on_hold": self = .paused
        default: return nil
        }
    }
}

extension Status {
    fileprivate var mal: String {
        switch self {
        case .reading: "reading"
        case .planning: "plan_to_read"
        case .completed: "completed"
        case .dropped: "dropped"
        case .paused: "on_hold"
        }
    }
}
