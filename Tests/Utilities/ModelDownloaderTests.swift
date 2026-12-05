//
//  ModelDownloaderTests.swift
//  Tests
//
//  Created by Angelo Carasig on 6/10/2026.
//

import CryptoKit
import Foundation
import Synchronization
import Testing

@testable import Aletheia

@Suite("ModelDownloader", .serialized)
struct ModelDownloaderTests {
    private final class FileServer: NetworkConfiguration {
        private let files: Mutex<[URL: Data]>
        private let log = Mutex<[URL]>([])

        init(_ files: [URL: Data]) {
            self.files = Mutex(files)
        }

        var fetched: [URL] { log.withLock { $0 } }

        func get<Model: Decodable>(url: URL, headers: [String: String]?) async throws -> Model {
            try JSONDecoder().decode(Model.self, from: try await get(url: url, headers: headers))
        }

        func get(url: URL, headers: [String: String]?) async throws -> Data {
            log.withLock { $0.append(url) }
            guard let data = files.withLock({ $0[url] }) else { throw NetworkError.offline }
            return data
        }

        func post<Request: Encodable, Response: Decodable>(
            url: URL, body: Request, headers: [String: String]?
        ) async throws -> Response {
            throw NetworkError.offline
        }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            throw NetworkError.offline
        }
    }

    private let option = RecommendationModelOption(
        packId: "test-\(UUID().uuidString)", name: "Test", subtitle: "",
        manifest: URL(string: "https://models.test/manifest.json")!, package: "test.mlpackage",
        contract: V3Pack.contract)
    private let base = URL(string: "https://models.test/2026.10/remote.mlpackage/")!
    private let contents: [String: Data] = [
        "Manifest.json": Data("{}".utf8),
        "Data/aletheia/display.sqlite": Data(repeating: 7, count: 4096),
    ]

    private func manifest(
        version: String = "2026.10", corrupt: String? = nil, contract: String? = nil
    ) -> String {
        let files = contents.keys.sorted().map { path in
            let data = contents[path]!
            let digest = path == corrupt ? String(repeating: "0", count: 64) : Self.sha(data)
            return #"{"path": "\#(path)", "bytes": \#(data.count), "sha256": "\#(digest)"}"#
        }
        let label = contract.map { #", "contract": "\#($0)""# } ?? ""
        return
            #"{"version": "\#(version)", "base": "\#(base.absoluteString)", "files": [\#(files.joined(separator: ","))]\#(label)}"#
    }

    private func server(_ manifest: String) -> FileServer {
        var files = [option.manifest: Data(manifest.utf8)]
        for (path, data) in contents { files[base.appending(path: path)] = data }
        return FileServer(files)
    }

    private static func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @Test
    func installs() async throws {
        let downloader = ModelDownloader(network: server(manifest()))
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }

        let manifest = try await downloader.manifest(for: option)
        let package = try await downloader.download(option, manifest) { _ in }

        let installed = try #require(ModelDownloader.installed(option))
        #expect(installed.version == "2026.10")
        #expect(installed.package == package)
        for (path, data) in contents {
            #expect(try Data(contentsOf: package.appending(path: path)) == data)
        }
    }

    @Test
    func discardsStaged() async throws {
        let downloader = ModelDownloader(network: server(manifest()))
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)
        let package = try await downloader.download(option, manifest) { _ in }
        let staged = package.deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: ".2026.11", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)

        ModelDownloader.discardStaged(option)

        #expect(!FileManager.default.fileExists(atPath: staged.path(percentEncoded: false)))
        #expect(ModelDownloader.installed(option)?.version == "2026.10")
    }

    @Test
    func rejectsCorruption() async throws {
        let downloader = ModelDownloader(
            network: server(manifest(corrupt: "Data/aletheia/display.sqlite")))
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)

        await #expect(throws: ModelError.self) {
            _ = try await downloader.download(option, manifest) { _ in }
        }

        #expect(ModelDownloader.installed(option) == nil)
    }

    @Test
    func describesCorruption() async throws {
        let downloader = ModelDownloader(
            network: server(manifest(corrupt: "Data/aletheia/display.sqlite")))
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)

        let error = await #expect(throws: ModelError.self) {
            _ = try await downloader.download(option, manifest) { _ in }
        }

        let failure = try #require(error)
        #expect(AppLog.describe(failure) == "display.sqlite sha256 mismatch")
        #expect(AppLog.level(for: failure) == .error)
    }

    @Test
    func describesStoppedTransfer() async throws {
        let network = FileServer([
            option.manifest: Data(manifest().utf8),
            base.appending(path: "Manifest.json"): contents["Manifest.json"]!,
        ])
        let downloader = ModelDownloader(network: network)
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)

        let error = await #expect(throws: ModelError.self) {
            _ = try await downloader.download(option, manifest) { _ in }
        }

        let description = AppLog.describe(try #require(error))
        #expect(description.hasPrefix("display.sqlite at "))
        #expect(description.hasSuffix(", network offline"))
        #expect(AppLog.level(for: try #require(error)) == .warning)
    }

    @Test
    func summarisesStaged() async throws {
        let downloader = ModelDownloader(network: server(manifest()))
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)
        let staged = try option.directory()
            .appending(path: "packages/.2026.10/\(option.package)/Data/aletheia/display.sqlite")
        try FileManager.default.createDirectory(
            at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents["Data/aletheia/display.sqlite"]!.write(to: staged)

        let summary = ModelDownloader.summary(option, manifest)

        #expect(summary.hasPrefix("2 files, "))
        #expect(summary.hasSuffix(" already on device"))
    }

    @Test
    func refusesTraversal() async throws {
        let hostile =
            #"{"version": "1", "base": "\#(base.absoluteString)", "files": [{"path": "../../escape", "bytes": 1, "sha256": "00"}]}"#
        let downloader = ModelDownloader(network: server(hostile))

        await #expect(throws: ModelError.self) {
            _ = try await downloader.manifest(for: option)
        }
    }

    @Test
    func refusesOtherContract() async throws {
        let network = server(manifest(contract: "aletheia.recommender/4"))
        let downloader = ModelDownloader(network: network)

        await #expect(throws: ModelError.self) {
            _ = try await downloader.manifest(for: option)
        }
        #expect(network.fetched == [option.manifest])
    }

    @Test
    func acceptsOwnContract() async throws {
        let downloader = ModelDownloader(network: server(manifest(contract: V3Pack.contract)))

        let manifest = try await downloader.manifest(for: option)

        #expect(manifest.contract == V3Pack.contract)
    }

    @Test
    func spaceNeeded() async throws {
        let downloader = ModelDownloader(network: server(manifest()))
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)
        let root = try option.directory()
            .appending(path: "packages/.2026.10/\(option.package)")
        let staged = root.appending(path: "Manifest.json")
        try FileManager.default.createDirectory(
            at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents["Manifest.json"]!.write(to: staged)

        let needed = ModelDownloader.spaceNeeded(manifest, in: root)

        let sqlite = Int64(contents["Data/aletheia/display.sqlite"]!.count)
        #expect(needed == sqlite + sqlite)
    }

    @Test
    func refusesWithoutSpace() async throws {
        let network = server(manifest())
        var downloader = ModelDownloader(network: network)
        downloader.available = { _ in 0 }
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let manifest = try await downloader.manifest(for: option)

        let error = await #expect(throws: ModelError.self) {
            _ = try await downloader.download(option, manifest) { _ in }
        }

        #expect(network.fetched == [option.manifest])
        #expect(ModelDownloader.installed(option) == nil)
        let failure = try #require(error)
        #expect(AppLog.describe(failure).hasPrefix("needs "))
        #expect(AppLog.describe(failure).hasSuffix(" free"))
        #expect(AppLog.level(for: failure) == .warning)
    }

    @Test
    func resumes() async throws {
        let network = server(manifest())
        let downloader = ModelDownloader(network: network)
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let staged = try option.directory()
            .appending(path: "packages/.2026.10/\(option.package)/Manifest.json")
        try FileManager.default.createDirectory(
            at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents["Manifest.json"]!.write(to: staged)
        let manifest = try await downloader.manifest(for: option)

        _ = try await downloader.download(option, manifest) { _ in }

        #expect(!network.fetched.contains(base.appending(path: "Manifest.json")))
        #expect(network.fetched.contains(base.appending(path: "Data/aletheia/display.sqlite")))
    }

    @Test
    func throttles() {
        let published = Mutex<[Int64]>([])
        let total: Int64 = 1_000_000
        let report = ModelDownloader.throttled(total: total) { done in
            published.withLock { $0.append(done) }
        }

        for done in stride(from: Int64(1), through: total, by: 1) { report(done) }

        let steps = published.withLock { $0 }
        #expect(steps.count <= 201)
        #expect(steps.last == total)
    }

    @Test
    func replacesOlder() async throws {
        defer { try? FileManager.default.removeItem(at: try! option.directory()) }
        let old = ModelDownloader(network: server(manifest(version: "2026.09")))
        _ = try await old.download(option, try await old.manifest(for: option)) { _ in }
        let new = ModelDownloader(network: server(manifest(version: "2026.10")))

        _ = try await new.download(option, try await new.manifest(for: option)) { _ in }

        let versions = try FileManager.default.contentsOfDirectory(
            atPath: option.directory().appending(path: "packages").path(percentEncoded: false))
        #expect(versions == ["2026.10"])
        #expect(ModelDownloader.installed(option)?.version == "2026.10")
    }
}
