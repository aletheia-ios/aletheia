//
//  Compositor+Recommendations.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import Foundation
import Observation

extension Compositor {
    @MainActor
    @Observable
    final class Recommendations {
        enum Operation: Equatable {
            case downloading
            case installing
            case removing

            var label: String {
                switch self {
                case .downloading: "Downloading"
                case .installing: "Preparing"
                case .removing: "Removing"
                }
            }
        }

        struct ModelState: Equatable {
            var installed: String?
            var available: ModelDownloader.Manifest?
            var done: Int64 = 0
            var total: Int64 = 0
            var operation: Operation?
            var failure: Failure?

            var progress: Double? {
                guard operation == .downloading, total > 0 else { return nil }
                return min(1, Double(done) / Double(total))
            }

            var hasUpdate: Bool {
                guard let installed, let available else { return false }
                return installed != available.version
            }
        }

        #if DEBUG
            private enum Demo {
                static let done: Int64 = 120_000_000
                static let total: Int64 = 480_000_000
            }
        #endif

        let service: RecommendationsService
        private let downloader: ModelDownloader
        private let log: AppLog

        private(set) var states: [String: ModelState] = [:]
        private(set) var selectedPackId: String?

        @ObservationIgnored private var running: Task<Void, Never>?
        @ObservationIgnored private var discardsStaged = false
        @ObservationIgnored private lazy var task = ContinuedTask(
            identifier: Constants.Tasks.models,
            log: log,
            tick: { [weak self] in
                guard let self,
                    let state = self.states.values.first(where: { $0.operation == .downloading }),
                    state.total > 0
                else { return nil }
                return ContinuedTask.Tick(
                    done: state.done, total: state.total,
                    subtitle:
                        "\(state.done.formatted(.byteCount(style: .file))) of \(state.total.formatted(.byteCount(style: .file)))"
                )
            }
        )

        nonisolated init(network: NetworkConfiguration, log: AppLog = .shared) {
            self.service = RecommendationsService(options: RecommendationModelOption.all)
            self.downloader = ModelDownloader(network: network)
            self.log = log
        }

        var isBusy: Bool {
            states.values.contains { $0.operation != nil }
        }

        func state(_ option: RecommendationModelOption) -> ModelState {
            #if DEBUG
                if DemoMode.holds("recommendations-downloading"),
                    option.packId == RecommendationModelOption.all.first?.packId
                {
                    var held = states[option.packId] ?? ModelState()
                    held.operation = .downloading
                    held.done = Demo.done
                    held.total = Demo.total
                    return held
                }
            #endif
            return states[option.packId] ?? ModelState()
        }

        func isSelected(_ option: RecommendationModelOption) -> Bool {
            option.packId == selectedPackId
        }

        func register() {
            task.register { [weak self] in self?.running?.cancel() }
        }

        func release(_ reason: String) {
            Task { [service] in await service.release(reason) }
        }

        func refresh() async {
            selectedPackId = await service.selectedPackId
            for option in RecommendationModelOption.all {
                update(option) { $0.installed = ModelDownloader.installed(option)?.version }
                do {
                    let manifest = try await downloader.manifest(for: option)
                    update(option) { $0.available = manifest }
                } catch {
                    guard !Failure.isCancellation(error) else { return }
                    log.log(
                        "\(option.name) update check failed - \(error)", category: .recommendations)
                    if case ModelError.unsupportedContract = error {
                        update(option) {
                            $0.failure = Failure(
                                presenting: error, fallback: "Couldn't Download Model")
                        }
                    }
                }
            }
        }

        func download(_ option: RecommendationModelOption) {
            start(option, download: true)
        }

        func select(_ option: RecommendationModelOption) {
            start(option, download: false)
        }

        func cancel(_ option: RecommendationModelOption) {
            guard state(option).operation == .downloading else { return }

            discardsStaged = true
            running?.cancel()
        }

        func remove(_ option: RecommendationModelOption) {
            guard !isBusy else { return }
            update(option) {
                $0.operation = .removing
                $0.failure = nil
            }
            running = Task {
                defer { finish(option) }
                do {
                    try await service.remove(option)
                    update(option) { $0.installed = nil }
                    selectedPackId = await service.selectedPackId
                } catch {
                    log.log("\(option.name) remove failed - \(error)", category: .recommendations)
                    update(option) {
                        $0.failure = Failure(presenting: error, fallback: "Couldn't Remove Model")
                    }
                }
            }
        }

        private func start(_ option: RecommendationModelOption, download: Bool) {
            guard !isBusy else { return }
            discardsStaged = false
            update(option) {
                $0.operation = download ? .downloading : .installing
                $0.failure = nil
                $0.done = 0
                $0.total = 0
            }
            running = Task {
                defer { finish(option) }
                var subject = option.name
                var step = download ? "download" : "prepare"
                do {
                    if download {
                        let manifest = try await downloader.manifest(for: option)
                        subject = "\(option.name) \(manifest.version)"
                        update(option) {
                            $0.available = manifest
                            $0.total = manifest.bytes
                        }
                        task.submit(
                            title: "Downloading \(option.name)",
                            subtitle: manifest.bytes.formatted(.byteCount(style: .file)))
                        log.log(
                            "\(subject) download started - \(ModelDownloader.summary(option, manifest))",
                            category: .recommendations)
                        let started = ContinuousClock.now
                        _ = try await downloader.download(
                            option, manifest, progress: reporter(option, total: manifest.bytes))
                        update(option) { $0.installed = manifest.version }
                        log.log(
                            "\(subject) downloaded in \(ModelDownloader.elapsed(since: started))",
                            category: .recommendations)
                    } else {
                        subject =
                            "\(option.name) \(ModelDownloader.installed(option)?.version ?? "unknown")"
                    }
                    step = "prepare"
                    update(option) { $0.operation = .installing }
                    try await service.install(option)
                    selectedPackId = option.packId
                } catch {
                    guard !Failure.isCancellation(error) else {
                        if discardsStaged { ModelDownloader.discardStaged(option) }

                        return
                    }

                    log.log("\(subject) \(step) failed - \(error)", category: .recommendations)
                    update(option) {
                        $0.failure = Failure(
                            presenting: error,
                            fallback: download
                                ? "Couldn't Download Model" : "Couldn't Install Model")
                    }
                }
            }
        }

        private func reporter(_ option: RecommendationModelOption, total: Int64)
            -> @Sendable (Int64) -> Void
        {
            ModelDownloader.throttled(total: total) { [weak self] done in
                Task { @MainActor [weak self] in
                    self?.update(option) { $0.done = done }
                }
            }
        }

        private func finish(_ option: RecommendationModelOption) {
            update(option) { $0.operation = nil }
            running = nil
            task.finish()
        }

        private func update(
            _ option: RecommendationModelOption, _ change: (inout ModelState) -> Void
        ) {
            change(&states[option.packId, default: ModelState()])
        }
    }
}
