//
//  DemoSources.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
    import UIKit
    import os

    struct DemoSources: Sendable {
        let cities: [String: String]
        let icons: URL

        struct City: Equatable {
            let name: String
            let icon: URL
            let baseURL: URL
        }

        private enum Layout {
            static let size = CGSize(width: 128, height: 128)
            static let cornerRadius: CGFloat = 28
            static let fontSize: CGFloat = 64
        }

        static let shared: DemoSources? = {
            guard let store = DemoStore.shared,
                let data = try? Data(contentsOf: store.root.appending(path: "cities.json")),
                let cities = try? JSONDecoder().decode([String: String].self, from: data)
            else { return nil }
            return DemoSources(cities: cities, icons: store.root.appending(path: "icons"))
        }()

        private static let unmapped = OSAllocatedUnfairLock(initialState: Set<String>())

        static let pingLatency = Duration.milliseconds(120)

        static func reachable(_ result: PingResult, replaying: Bool) -> PingResult {
            guard replaying, case .down = result.status else { return result }
            return PingResult(status: .healthy, latency: pingLatency)
        }

        func scrub(_ text: String) -> String {
            cities.reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
        }

        func city(for slug: String) -> City? {
            guard let name = cities[slug] else {
                if Self.unmapped.withLock({ $0.insert(slug).inserted }) {
                    AppLog.shared.log("demo city missing - \(slug)", level: .error, category: .app)
                }
                return nil
            }
            let stem =
                name
                .folding(
                    options: [.diacriticInsensitive, .caseInsensitive],
                    locale: .init(identifier: "en_US_POSIX")
                )
                .lowercased()
                .filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
            guard !stem.isEmpty,
                let baseURL = URL(string: "https://\(stem)\(DemoURLProtocol.standInSuffix)/")
            else {
                AppLog.shared.log("demo city unusable - \(slug)", level: .error, category: .app)
                return nil
            }
            return City(name: name, icon: icon(for: name, stem: stem), baseURL: baseURL)
        }

        private func icon(for name: String, stem: String) -> URL {
            let file = icons.appending(path: "\(stem).png")
            guard !FileManager.default.fileExists(atPath: file.path()) else { return file }

            let image = UIGraphicsImageRenderer(size: Layout.size).image { _ in
                let frame = CGRect(origin: .zero, size: Layout.size)
                UIColor.secondarySystemFill.resolvedColor(with: .init(userInterfaceStyle: .dark))
                    .setFill()
                UIBezierPath(roundedRect: frame, cornerRadius: Layout.cornerRadius).fill()
                let letter = NSAttributedString(
                    string: String(name.prefix(1)),
                    attributes: [
                        .font: UIFont.systemFont(ofSize: Layout.fontSize, weight: .semibold),
                        .foregroundColor: UIColor.white,
                    ])
                let size = letter.size()
                letter.draw(
                    at: CGPoint(
                        x: (frame.width - size.width) / 2, y: (frame.height - size.height) / 2))
            }
            try? FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
            try? image.pngData()?.write(to: file, options: .atomic)
            return file
        }
    }

    extension DemoMode {
        static func shown(_ url: URL, slug: String?) -> URL {
            guard let slug, let host = DemoSources.shared?.city(for: slug)?.baseURL.host(),
                var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
            else { return url }

            parts.host = host

            return parts.url ?? url
        }
    }
#endif
