//
//  DemoScripts.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
    import Foundation

    struct DemoScripts: Sendable {
        let store: DemoStore
        let scrubber: DemoScrubber
        var now: @Sendable () -> Date = { .now }

        static let shared: DemoScripts? = DemoStore.shared.map {
            DemoScripts(store: $0, scrubber: DemoScrubber(root: $0.root))
        }

        static func key(slug: String, export: String, arguments: String) -> String {
            "\(slug) \(export) \(DemoStore.canonical(arguments))"
        }

        static func failed(_ payload: String) -> Bool {
            let object =
                try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any]

            return object?["ok"] as? Bool == false
        }

        func payload(key: String, live: () async throws -> String) async throws -> String {
            switch store.mode {
            case .record:
                let clean = scrubber.scrub(try await live())
                if store.recordedDate == nil { try store.markRecorded(now()) }

                if Self.failed(clean) {
                    AppLog.shared.log("demo record failure - \(key)", level: .error, category: .app)
                    return clean
                }

                try store.write(Data(clean.utf8), "scripts", key: key)
                try scrubber.save()
                return clean
            case .replay:
                try await DemoMode.park("network")
                let saved = String(decoding: try store.read("scripts", key: key), as: UTF8.self)
                return DemoScrubber.shift(saved, byDays: days())
            }
        }

        private func days() -> Int {
            guard let recorded = store.recordedDate else { return 0 }
            let calendar = Calendar.current
            return calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: recorded),
                to: calendar.startOfDay(for: now())
            ).day ?? 0
        }
    }
#endif
