//
//  MangaBakaService.swift
//  Aletheia
//
//  Created by Angelo Carasig on 13/8/2026.
//

import Foundation

struct MangaBakaService: TrackerService, BulkListingTracker {
    let tracker: Tracker = .mangaBaka

    private let network: NetworkConfiguration

    init(network: NetworkConfiguration) {
        self.network = network
    }

    // MARK: Viewer

    func viewer(token: String) async throws -> TrackerViewer {
        let profile: Profile = try await get("/v1/my/profile", token: token)
        let entries = try? await list(token: token)

        return TrackerViewer(
            name: profile.displayName,
            avatar: nil,
            scoreFormat: profile.format,
            stats: entries.map(TrackerStats.init)
        )
    }

    // MARK: Search

    func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var items = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "limit", value: "20"),
        ]

        if !adult {
            items.append(URLQueryItem(name: "not_content_rating", value: "erotica"))
            items.append(URLQueryItem(name: "not_content_rating", value: "pornographic"))
        }

        let page: Envelope<[Series]> = try await decode(make("/v1/series/search", query: items))
        return page.data.filter(\.isLive).map(\.candidate)
    }

    // MARK: Entry

    func entry(remoteId: Int64, token: String) async throws -> TrackerEntry {
        try await entry(remoteId: remoteId, token: token, following: true)
    }

    private func entry(remoteId: Int64, token: String, following: Bool) async throws -> TrackerEntry
    {
        async let pending = media(remoteId)
        async let pendingListing = listing(remoteId, token: token)

        let series: Series
        do {
            series = try await pending
        } catch {
            _ = try? await pendingListing
            throw error
        }

        if following, series.state == "merged", let successor = series.merged_with,
            successor != remoteId
        {
            _ = try? await pendingListing
            return try await entry(remoteId: successor, token: token, following: false)
        }

        guard series.isLive else {
            _ = try? await pendingListing
            throw TrackerError.notFound
        }

        return series.entry(listed: try await pendingListing)
    }

    // MARK: List

    func list(token: String) async throws -> [TrackerListEntry] {
        var entries: [TrackerListEntry] = []
        var page = 1

        while true {
            let response: ListPage = try await decode(
                make(
                    "/v2/my/library",
                    token: token,
                    query: [
                        URLQueryItem(name: "page", value: String(page)),
                        URLQueryItem(name: "limit", value: "100"),
                    ]
                ))
            entries.append(contentsOf: response.data.compactMap(\.listEntry))

            guard !response.data.isEmpty, entries.count < response.pagination.count else { break }
            page += 1
        }

        return entries
    }

    // MARK: Write

    func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry {
        var patch = Patch()
        if let progress = update.progress {
            patch.progress_chapter = min(max(progress, 0), Self.progressCeiling)
        }
        if let status = update.status { patch.state = status.mangaBaka }
        if let score = update.score { patch.rating = min(max(score, 0), 100) }
        if let startDate = update.startDate {
            patch.start_date = Self.dateFormatter.string(from: startDate)
        }

        guard !patch.isEmpty else {
            return try await entry(remoteId: update.remoteId, token: token)
        }

        try await commit(patch, to: update.remoteId, token: token)

        return try await entry(remoteId: update.remoteId, token: token)
    }

    private func commit(_ patch: Patch, to remoteId: Int64, token: String) async throws {
        let patched = try await attempt(patch, to: remoteId, method: "PATCH", token: token)
        guard patched == 404 else { return }

        let created = try await attempt(patch, to: remoteId, method: "POST", token: token)
        guard created == 409 else { return }

        let repatched = try await attempt(patch, to: remoteId, method: "PATCH", token: token)
        guard (200...299).contains(repatched) else {
            throw TrackerError.rejected("MangaBaka would not record the change.")
        }
    }

    private func attempt(
        _ patch: Patch,
        to remoteId: Int64,
        method: String,
        token: String
    ) async throws -> Int {
        var request = make("/v1/my/library/\(remoteId)", token: token)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(patch)

        let (data, response) = try await perform(request)
        let status = response.statusCode

        guard (200...299).contains(status) || status == 404 || status == 409 else {
            throw Self.failure(status: status, body: data)
        }
        return status
    }

    func delete(_ entry: TrackerEntry, token: String) async throws {
        var request = make("/v1/my/library/\(entry.remoteId)", token: token)
        request.httpMethod = "DELETE"

        let (data, response) = try await perform(request)
        guard (200...299).contains(response.statusCode) || response.statusCode == 404 else {
            throw Self.failure(status: response.statusCode, body: data)
        }
    }

    // MARK: Reads

    private func media(_ remoteId: Int64) async throws -> Series {
        let envelope: Envelope<Series> = try await decode(make("/v1/series/\(remoteId)"))
        return envelope.data
    }

    private func listing(_ remoteId: Int64, token: String) async throws -> Listing? {
        let request = make("/v1/my/library/\(remoteId)", token: token)
        let (data, response) = try await perform(request)

        if response.statusCode == 404 { return nil }
        guard (200...299).contains(response.statusCode) else {
            throw Self.failure(status: response.statusCode, body: data)
        }

        guard let envelope = try? JSONDecoder().decode(Envelope<Listing>.self, from: data) else {
            throw TrackerError.unavailable
        }
        return envelope.data
    }

    // MARK: Transport

    private func get<Response: Decodable>(
        _ path: String,
        token: String,
        query: [URLQueryItem] = []
    ) async throws -> Response {
        let envelope: Envelope<Response> = try await decode(make(path, token: token, query: query))
        return envelope.data
    }

    private func make(_ path: String, token: String? = nil, query: [URLQueryItem] = [])
        -> URLRequest
    {
        var components = URLComponents(
            url: Constants.Trackers.mangaBakaAPI.appending(path: path),
            resolvingAgainstBaseURL: false
        )
        if !query.isEmpty { components?.queryItems = query }

        var request = URLRequest(
            url: components?.url ?? Constants.Trackers.mangaBakaAPI.appending(path: path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Constants.Trackers.userAgent, forHTTPHeaderField: "User-Agent")
        if let token { request.setValue(token, forHTTPHeaderField: "x-api-key") }
        return request
    }

    private func decode<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await perform(request)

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

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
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

    private static func failure(status: Int, body: Data?) -> TrackerError {
        let message =
            body
            .flatMap { try? JSONDecoder().decode(ErrorBody.self, from: $0) }
            .map(\.message)
            .flatMap { $0.isEmpty ? nil : $0 }

        switch status {
        case 401: return .reauthenticationRequired
        case 403: return .rejected(message ?? "This token is not allowed to do that.")
        case 404: return .notFound
        case 409: return .rejected(message ?? "This series is already on your list.")
        case 429: return .throttled(retryAfter: nil)
        case 400: return .rejected(message ?? "MangaBaka refused the change.")
        default: return .unavailable
        }
    }

    private static let progressCeiling = 10_000

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

// MARK: - Wire

private struct Envelope<Payload: Decodable>: Decodable {
    let data: Payload
}

private struct ListPage: Decodable {
    let data: [ListItem]
    let pagination: Pagination

    struct Pagination: Decodable { let count: Int }
}

private struct ListItem: Decodable {
    let entry: Entry?
    let series: SeriesLite?

    struct Entry: Decodable {
        let state: String?
        let progress_chapter: Double?
        let rating: Double?
    }

    struct SeriesLite: Decodable {
        let id: Int64
        let total_chapters: Double?
        let content_rating: String?
        let titles: [Title]?
        let cover: Cover?

        struct Title: Decodable {
            let language: String?
            let title: String
            let is_primary: Bool?
        }

        struct Cover: Decodable {
            let raw: String?
            let x350: String?
        }

        var display: URL? {
            (cover?.x350?.replacing("/x350@1/", with: "/x350@3/") ?? cover?.raw)
                .flatMap(URL.init(string:))
        }

        var preferredTitle: String {
            TitleLanguage.preferred(
                (titles ?? []).map {
                    .init(value: $0.title, language: $0.language, isPrimary: $0.is_primary == true)
                }) ?? "Untitled"
        }
    }

    var listEntry: TrackerListEntry? {
        guard let series else { return nil }
        return TrackerListEntry(
            remoteId: series.id,
            title: series.preferredTitle,
            cover: series.display,
            totalChapters: series.total_chapters.map { Int($0) },
            progress: entry?.progress_chapter.map { Int($0) } ?? 0,
            status: entry?.state,
            adult: series.content_rating == "erotica" || series.content_rating == "pornographic",
            score: entry?.rating.flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        )
    }
}

private struct ErrorBody: Decodable {
    let message: String
}

private struct Profile: Decodable {
    let nickname: String?
    let preferred_username: String?
    let rating_steps: Int?

    var displayName: String {
        [nickname, preferred_username]
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? "Signed in"
    }

    var format: ScoreFormat {
        switch rating_steps {
        case 5: .point10Decimal
        case 10: .point10
        case 20: .point5
        default: .point100
        }
    }
}

private struct Listing: Decodable {
    let id: Int64?
    let state: String?
    let rating: Double?
    let progress_chapter: Double?
    let progress_volume: Double?
}

private struct Patch: Encodable {
    var progress_chapter: Int?
    var state: String?
    var rating: Int?
    var start_date: String?

    var isEmpty: Bool {
        progress_chapter == nil && state == nil && rating == nil && start_date == nil
    }
}

private struct Series: Decodable {
    let id: Int64
    let state: String?
    let merged_with: Int64?
    let title: String
    let native_title: String?
    let romanized_title: String?
    let titles: [Title]?
    let cover: Cover?
    let authors: [String]?
    let artists: [String]?
    let description: String?
    let published: Published?
    let status: String?
    let content_rating: String?
    let type: String?
    let total_chapters: String?
    let tags_v2: [Tag]?

    struct Title: Decodable {
        let title: String?
        let language: String?
        let is_primary: Bool?
    }

    struct Published: Decodable {
        let start_date: String?
    }

    struct Tag: Decodable {
        let name: String?
        let is_genre: Bool?
        let is_spoiler: Bool?
    }

    struct Cover: Decodable {
        let raw: Raw?
        let x350: Variant?

        struct Raw: Decodable { let url: String? }
        struct Variant: Decodable { let x3: String? }

        var display: URL? { (x350?.x3 ?? raw?.url).flatMap(URL.init(string:)) }
        var original: URL? { raw?.url.flatMap(URL.init(string:)) }
    }

    var isLive: Bool { state == nil || state == "active" }

    var chapters: Int? {
        guard let total_chapters, let value = Int(total_chapters), value > 0 else { return nil }
        return value
    }

    var year: Int? {
        published?.start_date.flatMap { Int($0.prefix(4)) }
    }

    var credits: String? {
        var seen = Set<String>()
        let names = ((authors ?? []) + (artists ?? []))
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .prefix(2)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    var summary: String? {
        guard let description, !description.isEmpty else { return nil }
        return description
    }

    var shape: String? {
        switch type {
        case "manga", nil: nil
        case "oel": "OEL"
        case let other: other?.capitalized
        }
    }

    var publication: Publication {
        switch status {
        case "releasing": .Ongoing
        case "completed": .Completed
        case "hiatus": .Hiatus
        case "cancelled": .Cancelled
        default: .Unknown
        }
    }

    var classification: Classification {
        switch content_rating {
        case "safe": .Safe
        case "suggestive": .Suggestive
        case "erotica", "pornographic": .Explicit
        default: .Unknown
        }
    }

    var adult: Bool {
        content_rating == "erotica" || content_rating == "pornographic"
    }

    var preferred: String {
        let tagged = (titles ?? []).compactMap { entry in
            entry.title.map {
                TitleLanguage.Candidate(
                    value: $0, language: entry.language, isPrimary: entry.is_primary == true)
            }
        }
        return TitleLanguage.preferred([.init(value: title, language: nil)] + tagged) ?? title
    }

    var pool: [String] {
        var seen = Set<String>()
        let all =
            [title, native_title, romanized_title].compactMap { $0 }
            + (titles ?? []).compactMap(\.title)
        return all.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    var labels: [String] {
        (tags_v2 ?? [])
            .filter { $0.is_spoiler != true }
            .compactMap(\.name)
            .filter { !$0.isEmpty }
    }

    var candidate: TrackerCandidate {
        TrackerCandidate(
            id: id,
            title: preferred,
            cover: cover?.display,
            year: year,
            totalChapters: chapters,
            status: publication,
            adult: adult,
            authors: credits,
            synopsis: summary,
            format: shape
        )
    }

    func entry(listed: Listing?) -> TrackerEntry {
        TrackerEntry(
            remoteId: id,
            title: preferred,
            totalChapters: chapters,
            cover: cover?.display,
            year: year,
            authors: credits,
            synopsis: summary,
            format: shape,
            publication: publication,
            adult: adult,
            titles: pool,
            covers: [cover?.original].compactMap { $0 },
            tags: labels,
            classification: classification,
            entryId: listed.map { $0.id ?? id },
            status: listed?.state.flatMap(Status.init(mangaBaka:)),
            progress: listed?.progress_chapter.map { Int($0) } ?? 0,
            score: listed?.rating.flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        )
    }
}

// MARK: - Mapping

extension Status {
    init?(mangaBaka raw: String) {
        switch raw {
        case "reading", "rereading": self = .reading
        case "plan_to_read", "considering": self = .planning
        case "completed": self = .completed
        case "dropped": self = .dropped
        case "paused": self = .paused
        default: return nil
        }
    }
}

extension Status {
    var mangaBaka: String {
        switch self {
        case .reading: "reading"
        case .planning: "plan_to_read"
        case .completed: "completed"
        case .dropped: "dropped"
        case .paused: "paused"
        }
    }
}
