//
//  AniListService.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import Foundation

struct AniListService: TrackerService, BulkListingTracker {
    let tracker: Tracker = .anilist

    private let network: NetworkConfiguration

    init(network: NetworkConfiguration) {
        self.network = network
    }

    // MARK: Viewer

    func viewer(token: String) async throws -> TrackerViewer {
        let query = """
            query {
              Viewer {
                id name avatar { large } mediaListOptions { scoreFormat }
                statistics { manga { count chaptersRead meanScore } }
              }
            }
            """

        let response: ViewerResponse = try await send(query: query, token: token)
        let viewer = response.Viewer
        let manga = viewer.statistics?.manga

        return TrackerViewer(
            name: viewer.name,
            avatar: viewer.avatar?.large.flatMap(URL.init(string:)),
            scoreFormat: viewer.mediaListOptions?.scoreFormat ?? .point10,
            stats: manga.map {
                TrackerStats(
                    series: $0.count,
                    chapters: $0.chaptersRead,
                    meanScore: $0.meanScore.flatMap { $0 > 0 ? $0 : nil }
                )
            }
        )
    }

    // MARK: Search

    func search(_ query: String, adult: Bool, token: String) async throws -> [TrackerCandidate] {
        let document = """
            query ($q: String, $adult: Boolean) {
              Page(page: 1, perPage: 50) {
                media(search: $q, type: MANGA, isAdult: $adult, format_not_in: [NOVEL], sort: SEARCH_MATCH) {
                  id
                  title { romaji english native }
                  synonyms
                  coverImage { extraLarge }
                  chapters
                  status(version: 2)
                  isAdult
                  format
                  startDate { year }
                  description(asHtml: false)
                  staff(perPage: 2) { edges { role node { name { full } } } }
                }
              }
            }
            """

        let variables: [String: Any] =
            adult
            ? ["q": query]
            : ["q": query, "adult": false]

        let response: SearchResponse = try await send(
            query: document, variables: variables, token: token)

        return response.Page.media.map { media in
            TrackerCandidate(
                id: media.id,
                title: media.title.preferred(among: media.synonyms),
                cover: media.coverImage?.extraLarge.flatMap(URL.init(string:)),
                year: media.startDate?.year,
                totalChapters: media.chapters,
                status: media.status.publication,
                adult: media.isAdult ?? false,
                authors: media.credits,
                synopsis: media.summary,
                format: media.shape
            )
        }
    }

    // MARK: Entry

    func entry(remoteId: Int64, token: String) async throws -> TrackerEntry {
        let document = """
            query ($id: Int) {
              Media(id: $id, type: MANGA) {
                id
                title { romaji english native }
                chapters
                coverImage { extraLarge }
                status(version: 2)
                isAdult
                genres
                synonyms
                tags { name rank isAdult isGeneralSpoiler isMediaSpoiler }
                format
                startDate { year }
                description(asHtml: false)
                staff(perPage: 2) { edges { role node { name { full } } } }
                mediaListEntry {
                  id
                  status
                  progress
                  scoreRaw: score(format: POINT_100)
                }
              }
            }
            """

        let response: MediaResponse = try await send(
            query: document,
            variables: ["id": remoteId],
            token: token
        )
        return response.Media.entry
    }

    // MARK: List

    func list(token: String) async throws -> [TrackerListEntry] {
        let account = try await viewer(token: token)

        let document = """
            query ($userName: String) {
              MediaListCollection(userName: $userName, type: MANGA) {
                lists {
                  entries {
                    id
                    status
                    progress
                    media {
                      id
                      title { romaji english native }
                      synonyms
                      coverImage { extraLarge }
                      chapters
                      isAdult
                    }
                  }
                }
              }
            }
            """

        let response: ListCollectionResponse = try await send(
            query: document,
            variables: ["userName": account.name],
            token: token
        )

        var seen = Set<Int64>()
        var entries: [TrackerListEntry] = []

        for group in response.MediaListCollection.lists ?? [] {
            for entry in group.entries ?? [] {
                guard seen.insert(entry.id).inserted, let media = entry.media else { continue }
                entries.append(
                    TrackerListEntry(
                        remoteId: media.id,
                        title: media.title.preferred(among: media.synonyms),
                        cover: media.coverImage?.extraLarge.flatMap(URL.init(string:)),
                        totalChapters: media.chapters,
                        progress: entry.progress ?? 0,
                        status: entry.status,
                        adult: media.isAdult ?? false
                    ))
            }
        }

        return entries
    }

    // MARK: Write

    func save(_ update: TrackerUpdate, token: String) async throws -> TrackerEntry {
        var arguments = ["mediaId: $mediaId"]
        var declarations = ["$mediaId: Int"]
        var variables: [String: Any] = ["mediaId": update.remoteId]

        if let progress = update.progress {
            arguments.append("progress: $progress")
            declarations.append("$progress: Int")
            variables["progress"] = progress
        }

        if let status = update.status {
            arguments.append("status: $status")
            declarations.append("$status: MediaListStatus")
            variables["status"] = status.anilist
        }

        if let score = update.score {
            arguments.append("scoreRaw: $scoreRaw")
            declarations.append("$scoreRaw: Int")
            variables["scoreRaw"] = score
        }

        if let startDate = update.startDate {
            let parts = Calendar.current.dateComponents([.year, .month, .day], from: startDate)
            arguments.append("startedAt: $startedAt")
            declarations.append("$startedAt: FuzzyDateInput")
            variables["startedAt"] = [
                "year": parts.year ?? 0,
                "month": parts.month ?? 0,
                "day": parts.day ?? 0,
            ]
        }

        let document = """
            mutation (\(declarations.joined(separator: ", "))) {
              SaveMediaListEntry(\(arguments.joined(separator: ", "))) {
                id
                status
                progress
                scoreRaw: score(format: POINT_100)
                media { id title { romaji english native } synonyms chapters }
              }
            }
            """

        let response: SaveResponse = try await send(
            query: document, variables: variables, token: token)
        return response.SaveMediaListEntry.entry
    }

    func delete(_ entry: TrackerEntry, token: String) async throws {
        guard let entryId = entry.entryId else { return }

        let document = "mutation ($id: Int) { DeleteMediaListEntry(id: $id) { deleted } }"
        let _: DeleteResponse = try await send(
            query: document,
            variables: ["id": entryId],
            token: token
        )
    }

    // MARK: Transport

    private func send<Response: Decodable>(
        query: String,
        variables: [String: Any] = [:],
        token: String
    ) async throws -> Response {
        var request = URLRequest(url: Constants.Trackers.anilistAPI)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        var body: [String: Any] = ["query": query]
        if !variables.isEmpty { body["variables"] = variables }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let operation = Self.operation(in: query)

        let data: Data
        let response: HTTPURLResponse

        TrackerLog.sent(tracker, "POST", operation)

        do {
            (data, response) = try await network.send(request)
            TrackerLog.received(
                tracker, "POST", operation, status: response.statusCode, bytes: data.count)
        } catch is CancellationError {
            throw TrackerError.cancelled
        } catch NetworkError.cancelled {
            throw TrackerError.cancelled
        } catch NetworkError.offline {
            TrackerLog.unreachable(tracker, "POST", operation, NetworkError.offline)
            throw TrackerError.offline
        } catch {
            TrackerLog.unreachable(tracker, "POST", operation, error)
            throw TrackerError.unavailable
        }

        if response.statusCode == 429 {
            let retry = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
            throw TrackerError.throttled(retryAfter: retry)
        }

        let envelope = try? JSONDecoder().decode(Envelope<Response>.self, from: data)
        let errors = (try? JSONDecoder().decode(Errors.self, from: data))?.errors

        if let error = errors?.first,
            error.status == 400,
            error.message.localizedCaseInsensitiveContains("token")
        {
            throw TrackerError.reauthenticationRequired
        }

        if errors?.first?.status == 404 { throw TrackerError.notFound }

        if let payload = envelope?.data { return payload }

        if let error = errors?.first { throw TrackerError.rejected(error.message) }

        TrackerLog.undecodable(
            tracker,
            operation,
            expected: Response.self,
            error: DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "no data and no errors in the envelope")
            ),
            body: data
        )
        throw TrackerError.unavailable
    }

    private static func operation(in query: String) -> String {
        guard
            let line =
                query
                .split(separator: "\n", omittingEmptySubsequences: true)
                .first(where: { $0.contains("query ") || $0.contains("mutation ") })
        else { return "graphql" }

        let name =
            line
            .trimmingCharacters(in: .whitespaces)
            .prefix { $0 != "(" && $0 != "{" }
            .trimmingCharacters(in: .whitespaces)

        return name.isEmpty ? "graphql" : name
    }
}

// MARK: - Wire

private struct Envelope<Data: Decodable>: Decodable {
    let data: Data?
}

private struct Errors: Decodable {
    let errors: [GraphQLError]?
}

private struct GraphQLError: Decodable {
    let message: String
    let status: Int?
}

private struct ViewerResponse: Decodable {
    let Viewer: Viewer

    struct Viewer: Decodable {
        let id: Int64
        let name: String
        let avatar: Avatar?
        let mediaListOptions: Options?
        let statistics: Statistics?

        struct Avatar: Decodable { let large: String? }
        struct Options: Decodable { let scoreFormat: ScoreFormat? }
        struct Statistics: Decodable { let manga: Manga? }
        struct Manga: Decodable {
            let count: Int?
            let chaptersRead: Int?
            let meanScore: Double?
        }
    }
}

private struct SearchResponse: Decodable {
    let Page: Page

    struct Page: Decodable { let media: [Media] }
}

private struct MediaResponse: Decodable {
    let Media: Media
}

private struct ListCollectionResponse: Decodable {
    let MediaListCollection: Collection

    struct Collection: Decodable { let lists: [ListGroup]? }
    struct ListGroup: Decodable { let entries: [Entry]? }

    struct Entry: Decodable {
        let id: Int64
        let status: String?
        let progress: Int?
        let media: Media?
    }
}

private struct SaveResponse: Decodable {
    let SaveMediaListEntry: ListEntry
}

private struct DeleteResponse: Decodable {
    let DeleteMediaListEntry: Deleted?

    struct Deleted: Decodable { let deleted: Bool? }
}

private struct Media: Decodable {
    let id: Int64
    let title: Title
    let coverImage: Cover?
    let chapters: Int?
    let status: String?
    let isAdult: Bool?
    let format: String?
    let startDate: FuzzyDate?
    let mediaListEntry: Listing?
    let description: String?
    let staff: Staff?
    let genres: [String]?
    let synonyms: [String]?
    let tags: [Tag]?

    struct Cover: Decodable { let extraLarge: String? }
    struct FuzzyDate: Decodable { let year: Int? }

    struct Tag: Decodable {
        let name: String
        let rank: Int?
        let isAdult: Bool?
        let isGeneralSpoiler: Bool?
        let isMediaSpoiler: Bool?
    }

    struct Staff: Decodable {
        let edges: [Edge]?

        struct Edge: Decodable {
            let role: String?
            let node: Person?

            struct Person: Decodable {
                let name: Name?
                struct Name: Decodable { let full: String? }
            }
        }
    }

    var credits: String? {
        let names = (staff?.edges ?? []).compactMap { $0.node?.name?.full }
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    var shape: String? {
        switch format {
        case "ONE_SHOT": "One-shot"
        case "NOVEL": "Novel"
        case "MANGA": nil
        default: format?.capitalized
        }
    }

    var summary: String? {
        guard let description, !description.isEmpty else { return nil }
        let text = HTMLMarkdown.from(description)
        return text.isEmpty ? nil : text
    }

    var rating: Classification {
        if isAdult == true { return .Explicit }
        if genres?.contains("Ecchi") == true { return .Suggestive }
        return .Unknown
    }

    var vocabulary: [String] {
        (tags ?? [])
            .filter { ($0.rank ?? 0) >= 60 }
            .filter { $0.isGeneralSpoiler != true && $0.isMediaSpoiler != true }
            .map(\.name)
    }

    var entry: TrackerEntry {
        TrackerEntry(
            remoteId: id,
            title: title.preferred(among: synonyms),
            totalChapters: chapters,
            cover: coverImage?.extraLarge.flatMap(URL.init(string:)),
            year: startDate?.year,
            authors: credits,
            synopsis: summary,
            format: shape,
            publication: status.publication,
            adult: isAdult ?? false,
            titles: title.pool + (synonyms ?? []),
            covers: [coverImage?.extraLarge.flatMap(URL.init(string:))].compactMap { $0 },
            tags: vocabulary,
            classification: rating,
            entryId: mediaListEntry?.id,
            status: mediaListEntry?.status.flatMap(Status.init(anilist:)),
            progress: mediaListEntry?.progress ?? 0,
            score: mediaListEntry?.score
        )
    }
}

private struct Listing: Decodable {
    let id: Int64?
    let status: String?
    let progress: Int?
    let scoreRaw: Int?

    var score: Int? {
        scoreRaw.flatMap { $0 > 0 ? $0 : nil }
    }
}

private struct ListEntry: Decodable {
    let id: Int64?
    let status: String?
    let progress: Int?
    let scoreRaw: Int?
    let media: SavedMedia?

    struct SavedMedia: Decodable {
        let id: Int64
        let title: Title
        let synonyms: [String]?
        let chapters: Int?
    }

    var entry: TrackerEntry {
        TrackerEntry(
            remoteId: media?.id ?? 0,
            title: media.map { $0.title.preferred(among: $0.synonyms) } ?? "",
            totalChapters: media?.chapters,
            entryId: id,
            status: status.flatMap(Status.init(anilist:)),
            progress: progress ?? 0,
            score: scoreRaw.flatMap { $0 > 0 ? $0 : nil }
        )
    }
}

private struct Title: Decodable {
    let romaji: String?
    let english: String?
    let native: String?

    func preferred(among synonyms: [String]?) -> String {
        if let english, !english.isEmpty { return english }
        return TitleLanguage.firstEnglish(synonyms ?? [], over: romaji) ?? romaji ?? native
            ?? "Untitled"
    }

    var pool: [String] {
        var seen = Set<String>()
        return [romaji, english, native]
            .compactMap { $0 }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

// MARK: - Mapping

extension Optional where Wrapped == String {
    fileprivate var publication: Publication {
        switch self {
        case "RELEASING": .Ongoing
        case "FINISHED": .Completed
        case "HIATUS": .Hiatus
        case "CANCELLED": .Cancelled
        default: .Unknown
        }
    }
}

extension Status {
    init?(anilist raw: String) {
        switch raw {
        case "CURRENT", "REPEATING": self = .reading
        case "PLANNING": self = .planning
        case "COMPLETED": self = .completed
        case "DROPPED": self = .dropped
        case "PAUSED": self = .paused
        default: return nil
        }
    }
}

extension Status {
    var anilist: String {
        switch self {
        case .reading: "CURRENT"
        case .planning: "PLANNING"
        case .completed: "COMPLETED"
        case .dropped: "DROPPED"
        case .paused: "PAUSED"
        }
    }
}
