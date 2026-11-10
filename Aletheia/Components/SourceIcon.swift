//
//  SourceIcon.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import Kingfisher
import SwiftUI

enum Artwork: Hashable, Sendable {
    case asset(DeveloperToolsSupport.ImageResource)
    case file(URL)
}

struct SourceIcon: View {
    @Environment(\.dimensions) private var dimensions

    let artwork: Artwork?
    var size: CGFloat?
    var cornerRadius: CGFloat?

    init(_ artwork: Artwork?, size: CGFloat? = nil, cornerRadius: CGFloat? = nil) {
        self.artwork = artwork
        self.size = size
        self.cornerRadius = cornerRadius
    }

    init(_ url: URL?, size: CGFloat? = nil, cornerRadius: CGFloat? = nil) {
        self.init(url.map { .file($0) }, size: size, cornerRadius: cornerRadius)
    }

    private var side: CGFloat { size ?? dimensions.size.icon24 }
    private var radius: CGFloat { cornerRadius ?? dimensions.radius.radius4 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)

        Group {
            switch artwork {
            case .asset(let resource):
                Image(resource)
                    .resizable()
                    .scaledToFit()
            case .file(let url):
                KFImage(url)
                    .resizable()
                    .fade(duration: 0.2)
                    .scaledToFit()
            case nil:
                Image(systemName: "puzzlepiece.extension")
                    .font(.system(size: side * 0.5))
                    .foregroundStyle(.tertiary)
                    .frame(width: side, height: side)
                    .background(shape.fill(.quaternary))
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
    }
}
