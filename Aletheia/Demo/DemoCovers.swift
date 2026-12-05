//
//  DemoCovers.swift
//  Aletheia
//
//  Created by Angelo Carasig on 11/11/2026.
//

#if DEBUG
    import Foundation

    extension DemoMode {
        private static let hiddenCovers: Set<String> = [
            "https://cdn.atsu.moe/static/posters/IF489QOWrIzxL0YG.jpg",
            "https://cdn.atsu.moe/static/posters/IF489QOWrIzxL0YG-medium.avif",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/9a7f2dce-2303-4005-a4b0-bfb48a60d1bf.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/5881eeab-aff0-463b-aa6e-edafa6c9d0c8.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/2945e9d1-5fad-4519-8a69-a665b50ec631.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/a10f0767-40a6-4864-908b-40b4b66d401a.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/c7db3861-1d2a-405e-9a0c-2c4b7bf8df16.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/98630b5f-2468-4920-834f-527fdd932d67.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/5c92cdaf-a926-404f-8a27-2b5731acf16c.jpg",
            "https://uploads.mangadex.org/covers/7e3d081f-30f2-475d-83bb-e247cffea3d6/25b3ac1a-c749-417a-902b-9865f40e27ce.jpg",
        ]

        static func visibleClassification(_ classification: Classification?) -> Classification? {
            current != nil && classification == .Suggestive ? nil : classification
        }

        static func hidesCover(_ url: URL) -> Bool {
            current != nil && hiddenCovers.contains(url.absoluteString)
        }
    }
#endif
