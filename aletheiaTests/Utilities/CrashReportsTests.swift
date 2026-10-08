//
//  CrashReportsTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 8/10/2026.
//

import Foundation
import Testing
@testable import aletheia

@Suite("CrashReports")
struct CrashReportsTests {

    private let crashTree = """
        {"callStackPerThread": true, "callStacks": [
          {"threadAttributed": false, "callStackRootFrames": [
            {"binaryName": "libsystem_kernel.dylib", "offsetIntoBinaryTextSegment": 10}]},
          {"threadAttributed": true, "callStackRootFrames": [
            {"binaryName": "vImage", "offsetIntoBinaryTextSegment": 82932, "subFrames": [
              {"binaryName": "ImageIO", "offsetIntoBinaryTextSegment": 2546468, "subFrames": [
                {"binaryName": "ImageIO", "offsetIntoBinaryTextSegment": 2548412, "subFrames": [
                  {"binaryName": "UIKitCore", "offsetIntoBinaryTextSegment": 5892792, "subFrames": [
                    {"binaryName": "aletheia.debug.dylib", "offsetIntoBinaryTextSegment": 32004848, "subFrames": [
                      {"binaryName": "libdispatch.dylib", "offsetIntoBinaryTextSegment": 6568}]}]}]}]}]}]}]}
        """

    @Test
    func summarisesStack() {
        let stack = CrashReports.stack(Data(crashTree.utf8), app: "aletheia")

        #expect(stack == "vImage > ImageIO > UIKitCore > aletheia.debug.dylib+0x1e85af0")
    }

    @Test
    func capsSystemStack() {
        let json = """
            {"callStacks": [{"threadAttributed": true, "callStackRootFrames": [
              {"binaryName": "a", "subFrames": [{"binaryName": "b", "subFrames": [{"binaryName": "c",
                "subFrames": [{"binaryName": "d", "subFrames": [{"binaryName": "e"}]}]}]}]}]}]}
            """

        let stack = CrashReports.stack(Data(json.utf8), app: "aletheia")

        #expect(stack == "a > b > c > d")
    }

    @Test
    func rejectsGarbage() {
        #expect(CrashReports.stack(Data("{}".utf8), app: "aletheia") == nil)
    }

    @Test(arguments: [
            (NSNumber(value: 1), NSNumber(value: 11), "SIGSEGV EXC_BAD_ACCESS"),
            (NSNumber(value: 10), NSNumber(value: 6), "SIGABRT EXC_CRASH"),
            (NSNumber(value: 6), NSNumber(value: 5), "SIGTRAP EXC_BREAKPOINT"),
        ])
    func namesCause(exception: NSNumber, signal: NSNumber, expected: String) {
        #expect(CrashReports.names(exception: exception, signal: signal) == expected)
    }

    @Test
    func unknownCause() {
        #expect(CrashReports.names(exception: nil, signal: nil) == "unknown cause")
    }
}
