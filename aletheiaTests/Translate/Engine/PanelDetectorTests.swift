//
//  PanelDetectorTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import CoreML
import Foundation
import Testing
@testable import aletheia

private let package = URL(
    fileURLWithPath: "/Volumes/Main/Repositories/ml-models/export/panel-detector.mlpackage")

@Suite(
    "PanelDetector",
    .disabled(if: ProcessInfo.processInfo.environment["CI"] != nil, "runs locally, not in CI"),
    .enabled(
        if: FileManager.default.fileExists(atPath: package.path(percentEncoded: false)),
        "needs ml-models' panel-detector export on disk"))
struct PanelDetectorTests {

    @Test
    func acceptsPackage() async throws {
        let compiled = try await MLModel.compileModel(at: package)
        defer { try? FileManager.default.removeItem(at: compiled) }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        let model = try MLModel(contentsOf: compiled, configuration: configuration)

        let constraint = try PanelDetector.validated(model)

        #expect(constraint.pixelsWide == 640)
        #expect(constraint.pixelsHigh == 640)
    }
}
