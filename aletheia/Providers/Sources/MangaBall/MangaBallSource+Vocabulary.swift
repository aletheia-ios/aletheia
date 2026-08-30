//
//  MangaBallSource+Vocabulary.swift
//  aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import Foundation
import SwiftSoup

extension MangaBallSource {
    struct Tag {
        let id: String
        let name: String
        let sensitivity: SourceFilter.Sensitivity

        init(_ id: String, _ name: String, _ sensitivity: SourceFilter.Sensitivity = .none) {
            self.id = id
            self.name = name
            self.sensitivity = sensitivity
        }
    }

    static let tags: [Tag] = [
        .init("685148d115e8b86aae68e4f3", "Gore", .suggestive),
        .init("685146c5f3ed681c80f257e7", "Sexual Violence", .suggestive),
        .init("685148d115e8b86aae68e4ec", "4-Koma"),
        .init("685148cf15e8b86aae68e4de", "Adaptation"),
        .init("685148e915e8b86aae68e558", "Anthology"),
        .init("685148fe15e8b86aae68e5a7", "Award Winning"),
        .init("6851490e15e8b86aae68e5da", "Doujinshi"),
        .init("6851498215e8b86aae68e704", "Fan Colored"),
        .init("685148d615e8b86aae68e502", "Full Color"),
        .init("685148d915e8b86aae68e517", "Long Strip"),
        .init("6851493515e8b86aae68e64a", "Official Colored"),
        .init("685148eb15e8b86aae68e56c", "Oneshot"),
        .init("6851492e15e8b86aae68e633", "Self-Published"),
        .init("685148d715e8b86aae68e50d", "Web Comic"),
        .init("685146c5f3ed681c80f257e3", "Action"),
        .init("689371f0a943baf927094f03", "Adult", .adult),
        .init("685146c5f3ed681c80f257e6", "Adventure"),
        .init("685148ef15e8b86aae68e573", "Boys' Love", .suggestive),
        .init("685146c5f3ed681c80f257e5", "Comedy"),
        .init("685148da15e8b86aae68e51f", "Crime"),
        .init("685148cf15e8b86aae68e4dd", "Drama"),
        .init("6892a73ba943baf927094e37", "Ecchi", .suggestive),
        .init("685146c5f3ed681c80f257ea", "Fantasy"),
        .init("685148da15e8b86aae68e524", "Girls' Love", .suggestive),
        .init("685148db15e8b86aae68e527", "Historical"),
        .init("685148da15e8b86aae68e520", "Horror"),
        .init("685146c5f3ed681c80f257e9", "Isekai"),
        .init("694cc2d9f8014f5e0a63ac73", "Josei(W)"),
        .init("6851490d15e8b86aae68e5d4", "Magical Girls"),
        .init("68932d11a943baf927094e7b", "Mature", .suggestive),
        .init("6851490c15e8b86aae68e5d2", "Mecha"),
        .init("6851494e15e8b86aae68e66e", "Medical"),
        .init("685148d215e8b86aae68e4f4", "Mystery"),
        .init("685148e215e8b86aae68e544", "Philosophical"),
        .init("685148d715e8b86aae68e507", "Psychological"),
        .init("694cc2d9f8014f5e0a63ac75", "Revenge"),
        .init("685148cf15e8b86aae68e4db", "Romance"),
        .init("685148cf15e8b86aae68e4da", "Sci-Fi"),
        .init("694cc2d9f8014f5e0a63ac74", "Shoujo(G)"),
        .init("689f0ab1f2e66744c6091524", "Shounen Ai", .suggestive),
        .init("685148d015e8b86aae68e4e3", "Slice of Life"),
        .init("689371f2a943baf927094f04", "Smut", .adult),
        .init("685148f515e8b86aae68e588", "Sports"),
        .init("6851492915e8b86aae68e61c", "Superhero"),
        .init("685148d915e8b86aae68e51e", "Thriller"),
        .init("685148db15e8b86aae68e529", "Tragedy"),
        .init("68932c3ea943baf927094e77", "User Created"),
        .init("6851490715e8b86aae68e5c3", "Wuxia"),
        .init("68932f68a943baf927094eaa", "Yaoi", .suggestive),
        .init("6896a885a943baf927094f66", "Yuri", .suggestive),
        .init("68ecab8507ec62d87e62780f", "Comic"),
        .init("68ecab1e07ec62d87e627806", "Manga"),
        .init("68ecab4807ec62d87e62780b", "Manhua"),
        .init("68ecab3b07ec62d87e627809", "Manhwa"),
        .init("6a0026ba63a8d384c0a4be13", "3D"),
        .init("6851490d15e8b86aae68e5d5", "Aliens"),
        .init("685148e715e8b86aae68e54b", "Animals"),
        .init("68bf09ff8fdeab0b6a9bc2b7", "Comics"),
        .init("685148d215e8b86aae68e4f8", "Cooking"),
        .init("685148df15e8b86aae68e534", "Crossdressing"),
        .init("685148d915e8b86aae68e519", "Delinquents"),
        .init("685146c5f3ed681c80f257e4", "Demons"),
        .init("685148d715e8b86aae68e505", "Genderswap"),
        .init("685148d615e8b86aae68e501", "Ghosts"),
        .init("685148d015e8b86aae68e4e8", "Gyaru", .suggestive),
        .init("685146c5f3ed681c80f257e8", "Harem", .suggestive),
        .init("68bfceaf4dbc442a26519889", "Hentai", .adult),
        .init("685148f215e8b86aae68e584", "Incest", .adult),
        .init("685148d715e8b86aae68e506", "Loli", .adult),
        .init("685148d915e8b86aae68e518", "Mafia"),
        .init("685148d715e8b86aae68e509", "Magic"),
        .init("68f5f5ce5f29d3c1863dec3a", "Manhwa 18+", .adult),
        .init("6851490615e8b86aae68e5c2", "Martial Arts"),
        .init("685148e215e8b86aae68e541", "Military"),
        .init("685148db15e8b86aae68e52c", "Monster Girls"),
        .init("685146c5f3ed681c80f257e2", "Monsters"),
        .init("685148d015e8b86aae68e4e4", "Music"),
        .init("685148d715e8b86aae68e508", "Ninja"),
        .init("685148d315e8b86aae68e4fd", "Office Workers"),
        .init("6851498815e8b86aae68e714", "Police"),
        .init("685148e215e8b86aae68e540", "Post-Apocalyptic"),
        .init("685146c5f3ed681c80f257e1", "Reincarnation"),
        .init("685148df15e8b86aae68e533", "Reverse Harem", .suggestive),
        .init("6851490415e8b86aae68e5b9", "Samurai"),
        .init("685148d015e8b86aae68e4e7", "School Life"),
        .init("6a0025c263a8d384c0a4be07", "Seinen"),
        .init("685148d115e8b86aae68e4ed", "Shota", .adult),
        .init("685148db15e8b86aae68e528", "Supernatural"),
        .init("685148cf15e8b86aae68e4dc", "Survival"),
        .init("6851490c15e8b86aae68e5d1", "Time Travel"),
        .init("6851493515e8b86aae68e645", "Traditional Games"),
        .init("685148f915e8b86aae68e597", "Vampires"),
        .init("685148e115e8b86aae68e53c", "Video Games"),
        .init("6851492115e8b86aae68e602", "Villainess"),
        .init("68514a1115e8b86aae68e83e", "Virtual Reality"),
        .init("6851490c15e8b86aae68e5d3", "Zombies"),
    ]
}

extension MangaBallSource.Tag {
    static let options: [SourceFilter.Option] = MangaBallSource.tags.map {
        .init(id: $0.id, name: $0.name, sensitivity: $0.sensitivity)
    }

    static let sensitivities: [String: SourceFilter.Sensitivity] = Dictionary(
        MangaBallSource.tags.map { ($0.name.lowercased(), $0.sensitivity) },
        uniquingKeysWith: { first, _ in first }
    )
}
