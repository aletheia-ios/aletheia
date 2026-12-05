//
//  Compositor+DownloadsTests.swift
//  Tests
//
//  Created by Angelo Carasig on 19/9/2026.
//

import Foundation
import GRDB
import Synchronization
import Tagged
import Testing

@testable import Aletheia

@MainActor
@Suite("Compositor.Downloads", .timeLimit(.minutes(1)))
final class CompositorDownloadsTests {
    private let suiteName = "moe.aletheia.tests.\(UUID())"
    private let defaults: UserDefaults
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "downloads-\(UUID())", directoryHint: .isDirectory)
    private let network = HeldNetwork()

    private static let pages = [1, 2].map { URL(string: "https://example.test/page\($0).png")! }
    private static let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])

    init() throws {
        defaults = UserDefaults(suiteName: suiteName)!
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    private final class HeldNetwork: NetworkConfiguration {
        let base = StubNetwork()
        let held = Mutex<Set<URL>>([])
        private let parked = Mutex<[UUID: CheckedContinuation<Void, any Error>]>([:])

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            try await base.send(request)
        }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            try await base.get(url: url, headers: headers)
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            if held.withLock({ $0.contains(url) }) { try await park() }
            return try await base.send(URLRequest(url: url)).0
        }

        private func park() async throws {
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation {
                    (continuation: CheckedContinuation<Void, any Error>) in
                    let cancelled = parked.withLock { waiting -> Bool in
                        guard !Task.isCancelled else { return true }
                        waiting[id] = continuation
                        return false
                    }
                    if cancelled { continuation.resume(throwing: CancellationError()) }
                }
            } onCancel: {
                parked.withLock { $0.removeValue(forKey: id) }?.resume(
                    throwing: CancellationError())
            }
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            try await base.post(url: url, body: body, headers: headers)
        }
    }

    private struct TempStore: AssetStoring {
        let base: AssetStore

        func store(_ asset: Asset, progress: (@Sendable (Int, Int) -> Void)?) async throws -> String
        {
            try await base.store(asset, progress: progress)
        }

        func storeLocal(_ data: Data, key: String, folder: URL) throws -> String {
            try base.storeLocal(data, key: key, folder: folder)
        }

        func resolve(_ relative: String?) -> URL? {
            guard let relative, FileManager.default.fileExists(atPath: relative) else { return nil }
            return URL(filePath: relative)
        }

        func sweep(_ folder: URL, keeping live: Set<String>) throws -> Int {
            try base.sweep(folder, keeping: live)
        }
    }

    private struct Seeded {
        let series: SeriesRecord
        let source: SourceRecord
        let chapters: [ChapterRecord.ID]
    }

    private func seed(
        in client: DatabaseClient,
        _ chapters: [(number: Double, progress: Double, path: String?)]
    ) throws -> Seeded {
        try client.writer.write { db in
            let source = try Seed.source(in: db)
            let series = try Seed.series(title: "Tower", in: db)
            let origin = try Seed.origin(series: series, source: source, in: db)
            let ids = try chapters.map {
                try Seed.chapter(
                    $0.number, origin: origin, progress: $0.progress, path: $0.path, in: db
                ).id!
            }
            return Seeded(series: series, source: source, chapters: ids)
        }
    }

    private func queue(_ client: DatabaseClient) -> Compositor.Downloads {
        var source = FakeSource()
        source.pages = Self.pages.enumerated().map { PageURL(index: $0.offset, url: $0.element) }
        for page in Self.pages { network.base.serve(page, .init(body: Self.png)) }

        return Compositor.Downloads(
            database: client,
            registry: Compositor.Registry(sources: [source], database: client),
            store: TempStore(base: AssetStore(network: network)),
            root: root,
            defaults: defaults)
    }

    private func paths(_ ids: [ChapterRecord.ID], in client: DatabaseClient) throws -> [String?] {
        try client.reader.read { db in
            try ids.map { try ChapterRecord.fetchOne(db, key: $0.rawValue)?.path }
        }
    }

    private func files() -> [URL] {
        let walk = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey])
        return (walk?.allObjects as? [URL] ?? []).filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }

    private func drain(_ downloads: Compositor.Downloads, after enqueued: Task<Void, Never>? = nil)
        async
    {
        await enqueued?.value
        while let run = downloads.run { await run.value }
    }

    private func settled(
        _ downloads: Compositor.Downloads,
        _ ids: [ChapterRecord.ID],
        in client: DatabaseClient,
        after enqueued: Task<Void, Never>?
    ) async throws {
        await drain(downloads, after: enqueued)
        #expect(try paths(ids, in: client).allSatisfy { $0 != nil })
    }

    @Test
    func enqueueChapter() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]

        try await settled(downloads, [id], in: client, after: downloads.enqueue(chapter: id))

        let path = try #require(try paths([id], in: client)[0])
        #expect(path.hasPrefix(root.path(percentEncoded: false)))
        #expect(files().count == 2)
        #expect(downloads.order.isEmpty)
        #expect(downloads.index.isEmpty)
        #expect(defaults.array(forKey: Preferences.Key.downloadQueue) as? [Int] == [])
    }

    @Test
    func skipsUnqueueable() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil), (2, 0, "kept")])
        let dead = try await client.writer.write { db in
            let source = try Seed.source("dead", disabled: true, in: db)
            let origin = try Seed.origin("dead", series: seeded.series, source: source, in: db)
            return try Seed.chapter(3, origin: origin, in: db).id!
        }
        let downloads = queue(client)

        try await settled(
            downloads, [seeded.chapters[0]], in: client,
            after: downloads.enqueue(chapters: seeded.chapters + [dead]))

        #expect(try paths([seeded.chapters[1], dead], in: client) == ["kept", nil])
        #expect(network.base.requests.count == 2)
        #expect(downloads.order.isEmpty)
    }

    @Test
    func enqueueUnread() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(
            in: client, [(1, 1, nil), (2, 0.5, nil), (3, 0, nil), (4, 0, "kept")])
        let downloads = queue(client)
        let ids = seeded.chapters

        try await settled(
            downloads, [ids[1], ids[2]], in: client,
            after: downloads.enqueue(unreadFor: seeded.series.id!))

        #expect(try paths([ids[0], ids[3]], in: client) == [nil, "kept"])
        #expect(network.base.requests.count == 4)
    }

    @Test
    func enqueueAll() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 1, nil), (2, 0, nil), (3, 0, "kept")])
        let downloads = queue(client)
        let ids = seeded.chapters

        try await settled(
            downloads, [ids[0], ids[1]], in: client,
            after: downloads.enqueue(allFor: seeded.series.id!))

        #expect(try paths([ids[2]], in: client) == ["kept"])
        #expect(network.base.requests.count == 4)
    }

    @Test
    func cancel() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        network.held.withLock { $0 = [Self.pages[1]] }
        downloads.enqueue(chapter: id)
        await until { downloads.index[id]?.pagesDone == 1 }

        downloads.cancel(chapter: id)

        #expect(downloads.order.isEmpty)
        #expect(downloads.index[id] == nil)

        await drain(downloads)
        await downloads.sweep().value

        #expect(try paths([id], in: client) == [nil])
        #expect(files().isEmpty)
    }

    @Test
    func failureAndRetry() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        network.base.serve(Self.pages[1], .init(body: Data("<html>".utf8)))

        await drain(downloads, after: downloads.enqueue(chapter: id))

        #expect(downloads.index[id]?.isFailed == true)
        #expect(downloads.failures == 1)
        #expect(downloads.order.map(\.id) == [id])
        #expect(try paths([id], in: client) == [nil])

        network.base.serve(Self.pages[1], .init(body: Self.png))
        try await settled(downloads, [id], in: client, after: downloads.enqueue(chapter: id))

        #expect(downloads.order.isEmpty)
        #expect(downloads.failures == 0)
        #expect(files().count == 2)
    }

    @Test
    func deleteChapter() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        try await settled(downloads, [id], in: client, after: downloads.enqueue(chapter: id))

        await downloads.delete(chapter: id)?.value

        #expect(try paths([id], in: client) == [nil])
        #expect(files().isEmpty)
    }

    @Test
    func deleteChapters() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil), (2, 0, nil), (3, 0, nil)])
        let downloads = queue(client)
        let ids = seeded.chapters
        try await settled(downloads, ids, in: client, after: downloads.enqueue(chapters: ids))

        await downloads.delete(chapters: [ids[0], ids[1]])?.value

        let stored = try paths(ids, in: client)
        #expect(stored[0] == nil)
        #expect(stored[1] == nil)
        #expect(stored[2] != nil)
        #expect(files().count == 2)
    }

    @Test
    func deleteForSeries() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil), (2, 0, nil)])
        let downloads = queue(client)
        try await settled(
            downloads, seeded.chapters, in: client,
            after: downloads.enqueue(chapters: seeded.chapters))

        await downloads.delete(for: seeded.series.id!).value

        #expect(try paths(seeded.chapters, in: client) == [nil, nil])
        #expect(files().isEmpty)
    }

    @Test
    func survivesDisabledSource() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil), (2, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        try await settled(downloads, [id], in: client, after: downloads.enqueue(chapter: id))

        let best = try await client.writer.write { db in
            var source = seeded.source
            source.disabled = true
            try source.update(db)
            return
                try BestChapterView
                .filter(Column("seriesId") == seeded.series.id!.rawValue)
                .fetchAll(db)
                .filter { $0.rank == 1 && $0.isVisible }
        }

        #expect(best.map(\.chapterId) == [id.rawValue])
    }

    @Test
    func enqueueNext() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 1, nil), (2, 0, nil), (3, 0, nil), (4, 0, nil)])
        let downloads = queue(client)
        let ids = seeded.chapters

        try await settled(
            downloads, [ids[1], ids[2]], in: client,
            after: downloads.enqueue(next: 2, for: seeded.series.id!))

        #expect(try paths([ids[0], ids[3]], in: client) == [nil, nil])
    }

    @Test
    func waitsForWiFi() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        defaults.set(
            MobileDataDownloads.wifiOnly.rawValue, forKey: Preferences.Key.downloadsMobileData)
        downloads.network(metered: true)

        await downloads.enqueue(chapter: id)?.value

        #expect(downloads.waiting)
        #expect(!downloads.asking)
        #expect(downloads.run == nil)
        #expect(network.base.requests.isEmpty)

        downloads.network(metered: false)
        try await settled(downloads, [id], in: client, after: nil)

        #expect(!downloads.waiting)
    }

    @Test
    func asksOnMobileData() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        defaults.set(MobileDataDownloads.ask.rawValue, forKey: Preferences.Key.downloadsMobileData)
        downloads.network(metered: true)
        await downloads.enqueue(chapter: id)?.value
        #expect(downloads.asking)

        downloads.approve()
        try await settled(downloads, [id], in: client, after: nil)

        #expect(!downloads.asking)
        #expect(!downloads.waiting)
    }

    @Test
    func parksInFlight() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 0, nil)])
        let downloads = queue(client)
        let id = seeded.chapters[0]
        defaults.set(
            MobileDataDownloads.wifiOnly.rawValue, forKey: Preferences.Key.downloadsMobileData)
        network.held.withLock { $0 = [Self.pages[1]] }
        downloads.enqueue(chapter: id)
        await until { downloads.index[id]?.pagesDone == 1 }

        downloads.network(metered: true)
        await drain(downloads)

        #expect(downloads.waiting)
        #expect(downloads.order.map(\.id) == [id])
        #expect(downloads.index[id]?.state == .queued)
        #expect(try paths([id], in: client) == [nil])

        network.held.withLock { $0 = [] }
        downloads.network(metered: false)

        try await settled(downloads, [id], in: client, after: nil)
        #expect(downloads.order.isEmpty)
    }

    @Test(arguments: [
        (0, Set<Double>([3, 4])), (1, Set<Double>([2, 3])), (2, Set<Double>([1, 2])),
    ])
    func targets(keep: Int, expected: Set<Double>) {
        let targets = Compositor.Downloads.targets(
            finished: [3, 4], among: [1, 2, 3, 4, 5], keep: keep)

        #expect(targets == expected)
    }

    @Test
    func deletesAfterReading() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 1, nil), (2, 1, nil), (3, 1, nil), (4, 0, nil)])
        let downloads = queue(client)
        try await settled(
            downloads, seeded.chapters, in: client,
            after: downloads.enqueue(chapters: seeded.chapters))
        defaults.set(
            DeleteAfterReading.keepLast.rawValue,
            forKey: Preferences.Key.downloadsDeleteAfterReading)

        await downloads.deleteAfterReading(series: seeded.series.id!, finished: [3])?.value

        let paths = try paths(seeded.chapters, in: client)
        #expect(paths.map { $0 != nil } == [true, false, true, true])
        #expect(files().count == 6)
    }

    @Test
    func keepsWhenOff() async throws {
        let client = try DatabaseClient(inMemory: ())
        let seeded = try seed(in: client, [(1, 1, "one")])
        let downloads = queue(client)

        let task = downloads.deleteAfterReading(series: seeded.series.id!, finished: [1])

        #expect(task == nil)
    }
}
