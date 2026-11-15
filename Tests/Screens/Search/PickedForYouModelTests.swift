//
//  PickedForYouModelTests.swift
//  Tests
//
//  Created by Angelo Carasig on 15/11/2026.
//

import Foundation
import Testing
@testable import Aletheia

@MainActor
@Suite("PickedForYouModel", .timeLimit(.minutes(1)))
struct PickedForYouModelTests {

    private func model() throws -> PickedForYouModel {
        PickedForYouModel(
            service: RecommendationsService(options: []), database: try DatabaseClient(inMemory: ()))
    }

    @Test
    func resumeIgnoresIdleModel() throws {
        let model = try model()

        model.resume()

        #expect(model.phase == .hidden)
        #expect(model.picks.isEmpty)
    }

    @Test
    func releaseWithoutBuild() async {
        let service = RecommendationsService(options: [])

        await service.release("test")
        await service.release("test again")

        #expect(await service.isAvailable == false)
    }
}
