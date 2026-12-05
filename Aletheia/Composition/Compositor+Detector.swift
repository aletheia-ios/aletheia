//
//  Compositor+Detector.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/9/2026.
//

import Foundation
import Observation

extension Compositor {
    @MainActor
    @Observable
    final class Detector {
        enum Phase {
            case missing
            case downloading
            case preparing
            case failed
            case ready
        }

        enum Operation {
            case downloading
            case preparing
            case removing
        }

        private(set) var installed: String?
        private(set) var available: ModelDownloader.Manifest?
        private(set) var operation: Operation?
        private(set) var done: Int64 = 0
        private(set) var total: Int64 = 0
        private(set) var isReady = false
        private(set) var errorMessage: String?

        private let downloader: ModelDownloader
        private let log: AppLog

        nonisolated init(network: NetworkConfiguration, log: AppLog = .shared) {
            self.downloader = ModelDownloader(network: network)
            self.log = log
        }

        var isBusy: Bool { operation != nil }
        var isDownloaded: Bool { installed != nil }

        var hasUpdate: Bool {
            guard let installed, let available else { return false }
            return installed != available.version
        }

        var progress: Double? {
            guard operation == .downloading, total > 0 else { return nil }
            return min(1, Double(done) / Double(total))
        }

        var phase: Phase {
            if isReady { return .ready }
            if operation == .downloading { return .downloading }
            guard isDownloaded else { return .missing }
            return errorMessage == nil ? .preparing : .failed
        }

        func load() async {
            installed = ModelDownloader.installed(PanelDetector.model)?.version
            guard isDownloaded else {
                isReady = false
                return
            }
            guard !isReady, !isBusy else { return }
            operation = .preparing
            defer { operation = nil }
            await prepare()
        }

        func refresh() async {
            #if DEBUG
                if DemoMode.holds("translation-detector-downloading") {
                    (operation, done, total) = (.downloading, 48_000_000, 120_000_000)
                    return
                }
            #endif

            await load()

            do {
                available = try await downloader.manifest(for: PanelDetector.model)
            } catch {
                guard !Failure.isCancellation(error) else { return }
                log.log(
                    "\(subject(installed)) update check failed - \(error)", category: .translate)
                if case ModelError.unsupportedContract = error {
                    available = nil
                    present(error)
                }
            }
        }

        func download() {
            guard !isBusy else { return }
            operation = .downloading
            errorMessage = nil
            done = 0
            total = 0
            Task {
                defer { operation = nil }
                var subject = self.subject(nil)
                do {
                    let manifest = try await downloader.manifest(for: PanelDetector.model)
                    subject = self.subject(manifest.version)
                    available = manifest
                    total = manifest.bytes
                    log.log(
                        "\(subject) download started - \(ModelDownloader.summary(PanelDetector.model, manifest))",
                        category: .translate)
                    let started = ContinuousClock.now
                    _ = try await downloader.download(
                        PanelDetector.model, manifest, progress: reporter(total: manifest.bytes))
                    installed = manifest.version
                    log.log(
                        "\(subject) downloaded in \(ModelDownloader.elapsed(since: started))",
                        category: .translate)
                } catch {
                    guard !Failure.isCancellation(error) else { return }
                    log.log("\(subject) download failed - \(error)", category: .translate)
                    present(error)
                    return
                }
                operation = .preparing
                await prepare()
            }
        }

        func remove() {
            guard !isBusy else { return }
            operation = .removing
            isReady = false
            errorMessage = nil
            Task {
                defer { operation = nil }
                do {
                    try await PanelDetector.shared.remove()
                    installed = nil
                } catch {
                    installed = ModelDownloader.installed(PanelDetector.model)?.version
                    guard !Failure.isCancellation(error) else { return }
                    log.log("\(subject(installed)) remove failed - \(error)", category: .translate)
                    present(error)
                }
            }
        }

        private func prepare() async {
            let started = Date.now
            do {
                try await PanelDetector.shared.prepare()
                isReady = true
                errorMessage = nil
                log.log(
                    "\(subject(installed)) loaded in \(Int(Date.now.timeIntervalSince(started) * 1000))ms",
                    category: .translate)
            } catch {
                isReady = false
                guard !Failure.isCancellation(error) else { return }
                log.log("\(subject(installed)) prepare failed - \(error)", category: .translate)
                present(error)
            }
        }

        private func subject(_ version: String?) -> String {
            version.map { "panel detector \($0)" } ?? "panel detector"
        }

        private func present(_ error: Error) {
            errorMessage =
                (error as? DescribableError)?.failureReason
                ?? "Couldn't prepare the Panel Detector. Try again, or remove it and download it again."
        }

        private func reporter(total: Int64) -> @Sendable (Int64) -> Void {
            ModelDownloader.throttled(total: total) { [weak self] done in
                Task { @MainActor [weak self] in self?.done = done }
            }
        }
    }
}
