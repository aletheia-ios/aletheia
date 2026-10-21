//
//  DemoScrubber.swift
//  aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
import Foundation
import Synchronization

final class DemoScrubber: Sendable {
    private let file: URL
    private let names: Mutex<[String: String]>

    private static let groups = [
        "Lanternlight", "Paper Crane", "Moonwell", "Inkpot", "Velvet Hour", "Saltwind",
        "Quiet Ember", "Fernleaf", "Glasshouse", "Northbound", "Kitefall", "Amberlane",
        "Hollowpine", "Seabright", "Tidewater", "Wildthorn",
    ]
    private static let readers = [
        "mirae", "lune", "kaito", "sora", "ivy", "jun", "noor", "theo", "aiko", "remy",
        "hana", "eli", "mika", "oren", "suki", "wren",
    ]
    private static let dateKeys: Set<String> = ["publishedDate", "postedDate"]
    private static let dayMilliseconds = 86_400_000.0

    init(root: URL) {
        file = root.appending(path: "names.json")
        let saved = (try? Data(contentsOf: file))
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }
        names = Mutex(saved ?? [:])
    }

    func group(_ real: String) -> String { name(for: "group:\(real)", from: Self.groups) }

    func reader(_ real: String) -> String { name(for: "reader:\(real)", from: Self.readers) }

    func scrub(_ payload: String) -> String {
        Self.rewrite(payload) { walk($0) }
    }

    func save() throws {
        let data = try JSONEncoder().encode(names.withLock { $0 })
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }

    static func shift(_ payload: String, byDays days: Int) -> String {
        guard days != 0 else { return payload }
        let delta = Double(days) * dayMilliseconds
        func move(_ value: Any) -> Any {
            switch value {
            case let dictionary as [String: Any]:
                return dictionary.reduce(into: [String: Any]()) { out, pair in
                    if dateKeys.contains(pair.key), let stamp = pair.value as? Double {
                        out[pair.key] = stamp + delta
                    } else {
                        out[pair.key] = move(pair.value)
                    }
                }
            case let array as [Any]:
                return array.map(move)
            default:
                return value
            }
        }
        return rewrite(payload, move)
    }

    private func name(for key: String, from pool: [String]) -> String {
        names.withLock { names in
            if let known = names[key] { return known }
            let prefix = key.prefix { $0 != ":" }
            let used = names.keys.filter { $0.hasPrefix(prefix) }.count
            let base = pool[used % pool.count]
            let made = used < pool.count ? base : "\(base) \(used / pool.count + 1)"
            names[key] = made
            return made
        }
    }

    private func walk(_ value: Any) -> Any {
        switch value {
        case let dictionary as [String: Any]:
            return dictionary.reduce(into: [String: Any]()) { out, pair in
                switch (pair.key, pair.value) {
                case ("scanlator", let real as String) where !real.isEmpty:
                    out[pair.key] = group(real)
                case ("author", var author as [String: Any]):
                    if let real = author["name"] as? String { author["name"] = reader(real) }
                    author["avatar"] = nil
                    author["profileURL"] = nil
                    out[pair.key] = author
                default:
                    out[pair.key] = walk(pair.value)
                }
            }
        case let array as [Any]:
            return array.map(walk)
        default:
            return value
        }
    }

    private static func rewrite(_ payload: String, _ transform: (Any) -> Any) -> String {
        guard
            let object = try? JSONSerialization.jsonObject(
                with: Data(payload.utf8), options: .fragmentsAllowed),
            let data = try? JSONSerialization.data(
                withJSONObject: transform(object),
                options: [.sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes])
        else { return payload }
        return String(decoding: data, as: UTF8.self)
    }
}
#endif
