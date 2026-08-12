//
//  MangaBallTests.swift
//  aletheiaTests
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Testing
import Foundation
@testable import aletheia

@Suite("MangaBall")
struct MangaBallTests {

    @Test
    func sanitisesQueries() {
        #expect(MangaBallSource.sanitized("the system") == "the")
        #expect(MangaBallSource.sanitized("System of Blades") == "of Blades")
        #expect(MangaBallSource.sanitized("system\u{2019}s edge") == "edge")
        #expect(MangaBallSource.sanitized("the system's edge") == "the edge")
        #expect(MangaBallSource.sanitized("systems systemic") == "systems systemic")
        #expect(MangaBallSource.sanitized("solo leveling") == "solo leveling")
    }

    @Test
    func mapsLanguages() {
        #expect(MangaBallSource.language("en") == .english)
        #expect(MangaBallSource.language("zh") == .chinese)
        #expect(MangaBallSource.language("jp") == .japanese)
        #expect(MangaBallSource.language("kr") == .korean)
        #expect(MangaBallSource.language("ja") == .japanese)
        #expect(MangaBallSource.language("ko") == .korean)
        #expect(MangaBallSource.language("es-419") == nil)
        #expect(MangaBallSource.language("pt-br") == nil)
        #expect(MangaBallSource.language(nil) == nil)
    }

    @Test
    func boundsChapterNumbers() {
        let real = (1...261).map(Double.init)
        let ceiling = MangaBallSource.ceiling(for: real + [8217])
        #expect(8217 > ceiling)
        #expect(261 <= ceiling)

        let long = (1...4000).map(Double.init)
        #expect(4000 <= MangaBallSource.ceiling(for: long))

        #expect(120 <= MangaBallSource.ceiling(for: [1, 2, 3]))
    }
}
