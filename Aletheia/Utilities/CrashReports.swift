//
//  CrashReports.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import MetricKit

final class CrashReports: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = CrashReports()

    private static let hangFloor: TimeInterval = 1
    private static let stackDepth = 4

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads { record(payload) }
    }

    private func record(_ payload: MXDiagnosticPayload) {
        let when = payload.timeStampEnd.formatted(date: .abbreviated, time: .shortened)
        let app = Bundle.main.executableURL?.lastPathComponent ?? "Aletheia"

        for crash in payload.crashDiagnostics ?? [] {
            var cause = Self.names(exception: crash.exceptionType, signal: crash.signal)
            if let reason = crash.exceptionReason {
                cause += " \(reason.exceptionName) (\(reason.className))"
            }
            let stack = Self.stack(crash.callStackTree.jsonRepresentation(), app: app)
            AppLog.shared.log(
                "\(Self.build(crash)) crashed around \(when) - \(cause)\(stack.map { ", stack \($0)" } ?? ""), \(crash.metaData.osVersion)",
                level: .error, category: .crash)
        }

        for hang in payload.hangDiagnostics ?? [] {
            let seconds = hang.hangDuration.converted(to: .seconds).value
            guard seconds >= Self.hangFloor else { continue }
            let stack = Self.stack(hang.callStackTree.jsonRepresentation(), app: app)
            AppLog.shared.log(
                "\(Self.build(hang)) hung for \(String(format: "%.1f", seconds))s around \(when)\(stack.map { " - stack \($0)" } ?? "")",
                level: .warning, category: .crash)
        }

        for cpu in payload.cpuExceptionDiagnostics ?? [] {
            let used = cpu.totalCPUTime.converted(to: .seconds).value
            let over = cpu.totalSampledTime.converted(to: .seconds).value
            AppLog.shared.log(
                "\(Self.build(cpu)) stopped for cpu use around \(when) - \(Int(used))s of cpu in \(Int(over))s",
                level: .error, category: .crash)
        }

        for disk in payload.diskWriteExceptionDiagnostics ?? [] {
            let bytes = Int64(disk.totalWritesCaused.converted(to: .bytes).value)
            AppLog.shared.log(
                "\(Self.build(disk)) flagged for disk writes around \(when) - \(bytes.formatted(.byteCount(style: .file))) written",
                level: .warning, category: .crash)
        }
    }

    private static func build(_ diagnostic: MXDiagnostic) -> String {
        "app \(diagnostic.applicationVersion) (\(diagnostic.metaData.applicationBuildVersion))"
    }

    static func names(exception: NSNumber?, signal: NSNumber?) -> String {
        let exceptions = [
            1: "EXC_BAD_ACCESS", 2: "EXC_BAD_INSTRUCTION", 3: "EXC_ARITHMETIC", 5: "EXC_SOFTWARE",
            6: "EXC_BREAKPOINT", 10: "EXC_CRASH", 11: "EXC_RESOURCE", 12: "EXC_GUARD",
        ]
        let signals = [
            4: "SIGILL", 5: "SIGTRAP", 6: "SIGABRT", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGBUS",
            11: "SIGSEGV",
        ]
        let parts = [
            signal.map { signals[$0.intValue] ?? "signal \($0)" },
            exception.map { exceptions[$0.intValue] ?? "exception \($0)" },
        ].compactMap(\.self)
        return parts.isEmpty ? "unknown cause" : parts.joined(separator: " ")
    }

    static func stack(_ json: Data, app: String) -> String? {
        struct Tree: Decodable {
            let callStacks: [Stack]
        }
        struct Stack: Decodable {
            let threadAttributed: Bool?
            let callStackRootFrames: [Frame]
        }
        struct Frame: Decodable {
            let binaryName: String?
            let offsetIntoBinaryTextSegment: Int?
            let subFrames: [Frame]?
        }

        guard let tree = try? JSONDecoder().decode(Tree.self, from: json),
            let stack = tree.callStacks.first(where: { $0.threadAttributed == true })
                ?? tree.callStacks.first,
            var frame = stack.callStackRootFrames.first
        else { return nil }

        var binaries: [String] = []
        var own: String?
        while true {
            let name = frame.binaryName ?? "?"
            if name.hasPrefix(app) {
                own = "\(name)+0x\(String(frame.offsetIntoBinaryTextSegment ?? 0, radix: 16))"
                break
            }
            if binaries.last != name, binaries.count < stackDepth { binaries.append(name) }
            guard let next = frame.subFrames?.first else { break }
            frame = next
        }
        let parts = binaries + (own.map { [$0] } ?? [])
        return parts.isEmpty ? nil : parts.joined(separator: " > ")
    }
}
