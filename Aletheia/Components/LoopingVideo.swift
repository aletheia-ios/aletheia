//
//  LoopingVideo.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import AVKit
import SwiftUI

struct LoopingVideo: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.load(url)
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.load(url)
    }

    static func dismantleUIView(_ view: PlayerView, coordinator: ()) {
        view.stop()
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        private static let session: Void = {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
        }()

        private var looper: AVPlayerLooper?
        private var loaded: URL?

        private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

        func load(_ url: URL) {
            guard loaded != url else { return }
            loaded = url

            _ = Self.session

            let queue = AVQueuePlayer()
            queue.isMuted = true

            looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))

            playerLayer.player = queue
            playerLayer.videoGravity = .resizeAspect
            queue.play()
        }

        func stop() {
            playerLayer.player?.pause()
            playerLayer.player = nil
            looper = nil
        }
    }
}
