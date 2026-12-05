//
//  SourcePresetViewModel.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Observation

@MainActor
@Observable
final class SourcePresetViewModel {
    enum Phase {
        case loading
        case loaded([SeriesStub])
        case failed(Failure)
    }

    private let source: Source
    private let preset: SourcePreset
    private let correlator: Correlator

    private(set) var phase: Phase = .loading

    var isIdle: Bool {
        if case .loading = phase { return true }
        return false
    }

    init(source: Source, preset: SourcePreset, database: DatabaseClient) {
        self.source = source
        self.preset = preset
        self.correlator = Correlator(sourceSlug: source.descriptor.slug, database: database)
    }

    func match(for stub: SeriesStub) -> SeriesMatch? {
        correlator[stub]
    }

    func stop() {
        correlator.stop()
    }

    func resume() {
        guard case .loaded(let items) = phase else { return }
        correlator.observe(items)
    }

    func load() async {
        phase = .loading

        do {
            #if DEBUG
                try await DemoMode.park("source-home")
            #endif

            let page = try await source.search(preset.query())

            #if DEBUG
                phase = .loaded(DemoMode.faults("source-preset-empty") ? [] : page.items)
            #else
                phase = .loaded(page.items)
            #endif

            resume()
        } catch {
            guard !Failure.isCancellation(error) else { return }

            AppLog.shared.log(
                "preset '\(preset.id)' load failed - \(error)", level: .error,
                category: .sources)
            phase = .failed(Failure(error, fallback: "Couldn't Load"))
        }
    }
}
