//
//  LaunchPerf.swift
//  aletheiaPerf
//
//  Created by Angelo Carasig on 16/10/2026.
//

import XCTest

final class LaunchPerf: PerfCase {
    func testColdLaunch() {
        let options = XCTMeasureOptions()
        options.iterationCount = Self.iterations

        measure(
            metrics: [
                XCTApplicationLaunchMetric(waitUntilResponsive: true),
                interval("Open Database"),
                interval("Seed Sources"),
                interval("Clean Up"),
                interval("Apply Smart Collections"),
                interval("Start Services"),
                interval("Home Ready"),
            ],
            options: options
        ) {
            launchHome()
        }
    }
}
