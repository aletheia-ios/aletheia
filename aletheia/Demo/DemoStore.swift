//
//  DemoStore.swift
//  aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

#if DEBUG
import Foundation

enum DemoMode: String, Sendable {
    case record
    case replay

    static let flag = "AletheiaDemo"

    static var current: DemoMode? {
        UserDefaults.standard.string(forKey: flag).flatMap(DemoMode.init(rawValue:))
    }
}

struct DemoStore: Sendable {
    let mode: DemoMode
    let root: URL

    struct Miss: Error, CustomStringConvertible {
        let key: String
        var description: String { "no saved answer for \(key)" }
    }

    static let folder = URL.applicationSupportDirectory
        .appending(path: "Demo", directoryHint: .isDirectory)

    static let shared: DemoStore? = DemoMode.current.map { DemoStore(mode: $0, root: folder) }

    func read(_ namespace: String, key: String) throws -> Data {
        guard let data = try? Data(contentsOf: file(namespace, key)) else {
            AppLog.shared.log("demo miss - \(key)", level: .error, category: .app)
            throw Miss(key: key)
        }
        return data
    }

    func write(_ data: Data, _ namespace: String, key: String) throws {
        let file = file(namespace, key)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        try Data(key.utf8).write(to: file.appendingPathExtension("key"), options: .atomic)
    }

    var recordedDate: Date? {
        (try? Data(contentsOf: root.appending(path: "recorded")))
            .flatMap { Double(String(decoding: $0, as: UTF8.self)) }
            .map(Date.init(timeIntervalSince1970:))
    }

    func markRecorded(_ date: Date) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(String(date.timeIntervalSince1970).utf8)
            .write(to: root.appending(path: "recorded"), options: .atomic)
    }

    private func file(_ namespace: String, _ key: String) -> URL {
        root.appending(path: namespace).appending(path: Checksum.hex(key))
    }

    static func canonical(_ text: String) -> String {
        guard
            let object = try? JSONSerialization.jsonObject(
                with: Data(text.utf8), options: .fragmentsAllowed),
            let data = try? JSONSerialization.data(
                withJSONObject: object,
                options: [.sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes])
        else { return text }
        return String(decoding: data, as: UTF8.self)
    }
}
#endif
