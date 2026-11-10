//
//  ScreenMapCase.swift
//  Demos
//
//  Created by Angelo Carasig on 6/11/2026.
//

import XCTest

enum ScreenMapMode {
    case populated
    case empty
    case offline
    case loading
}

class ScreenMapCase: DemoCase {
    private enum Environment {
        static let out = "SCREEN_MAP_OUT"
        static let nodes = "SCREEN_MAP_NODES"
        static let demo = "SCREEN_MAP_DEMO"
    }

    private static let validIds: Set<String> = {
        guard let path = ProcessInfo.processInfo.environment[Environment.nodes],
            let data = FileManager.default.contents(atPath: path),
            let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let nodes = document["nodes"] as? [[String: Any]]
        else { return [] }
        return Set(nodes.compactMap { $0["id"] as? String })
    }()

    func launch(
        _ mode: ScreenMapMode = .populated, hold: [String] = [], fault: [String] = [],
        reachesTabs: Bool = true, trackers: String? = nil, bare: Bool = false,
        arguments: [String] = []
    ) {
        app.launchArguments = [
            "-AletheiaDemo", ProcessInfo.processInfo.environment[Environment.demo] ?? "replay",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-library.filter", "none",
        ]

        var held = hold

        switch mode {
        case .populated:
            app.launchArguments += seeded
        case .empty:
            app.launchArguments += ["-AletheiaDemoEmpty", "YES"]
        case .offline:
            app.launchArguments += seeded + ["-AletheiaDemoOffline", "YES"]
        case .loading:
            app.launchArguments += seeded
            held.append("YES")
        }

        if let trackers { app.launchArguments += ["-AletheiaDemoTrackers", trackers] }
        if bare { app.launchArguments += ["-AletheiaDemoBare", "YES"] }
        app.launchArguments += arguments

        if !held.isEmpty { app.launchArguments += ["-AletheiaDemoHold", held.joined(separator: ",")] }
        if !fault.isEmpty { app.launchArguments += ["-AletheiaDemoFault", fault.joined(separator: ",")] }

        launch()

        guard reachesTabs else { return }

        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 120), "never appeared: tab bar after launch")
    }

    override func expect(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: 20) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.lifetime = .keepAlways
            add(shot)
        }

        super.expect(element, file: file, line: line)
    }

    private var seeded: [String] {
        ["-AletheiaDemoRestore", "YES", "-AletheiaDemoRestored", "NO"]
    }

    func capture(
        _ id: String,
        settledOn element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let directory = ProcessInfo.processInfo.environment[Environment.out] else {
            XCTFail("\(Environment.out) is not set", file: file, line: line)
            return
        }

        guard Self.validIds.contains(id) else {
            XCTFail("\(id) is not a node in screens.json", file: file, line: line)
            return
        }

        expect(element, file: file, line: line)
        _ = element.frame

        let png = XCUIScreen.main.screenshot().pngRepresentation
        let url = URL(filePath: directory, directoryHint: .isDirectory).appending(path: "\(id).png")

        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url, options: .atomic)
        } catch {
            XCTFail("could not write \(url.path): \(error)", file: file, line: line)
        }
    }
}
