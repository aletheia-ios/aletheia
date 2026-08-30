//
//  CommentMedia.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import AVFoundation
import Kingfisher
import SwiftUI

private enum Media {
    static let fillOpacity: Double = 0.1

    static func width(_ aspect: CGFloat?, height: CGFloat) -> CGFloat? {
        aspect.map { height * $0 }
    }
}

struct CommentImage: View {
    let url: URL
    let height: CGFloat

    @Environment(\.dimensions) private var dimensions

    @State private var aspect: CGFloat?

    var body: some View {
        KFAnimatedImage(url)
            .placeholder {
                RoundedRectangle(cornerRadius: dimensions.radius.radius8, style: .continuous)
                    .fill(.primary.opacity(Media.fillOpacity))
                    .shimmer()
            }
            .onSuccess { result in
                let size = result.image.size
                guard size.height > 0 else { return }
                aspect = size.width / size.height
            }
            .fade(duration: 0.25)
            .configure { $0.contentMode = .scaleAspectFit }
            .frame(maxWidth: Media.width(aspect, height: height), maxHeight: height)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
    }
}

struct CommentVideo: View {
    let url: URL
    let height: CGFloat

    @Environment(\.dimensions) private var dimensions

    @State private var aspect: CGFloat?

    var body: some View {
        LoopingVideo(url: url)
            .frame(maxWidth: Media.width(aspect, height: height), maxHeight: height)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius8, style: .continuous))
            .task {
                let asset = AVURLAsset(url: url)

                guard
                    let track = try? await asset.loadTracks(withMediaType: .video).first,
                    let size = try? await track.load(.naturalSize),
                    size.height > 0
                else { return }

                aspect = size.width / size.height
            }
    }
}
