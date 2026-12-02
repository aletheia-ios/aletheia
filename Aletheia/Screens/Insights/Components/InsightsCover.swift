//
//  InsightsCover.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Kingfisher
import SwiftUI
import UIKit

struct InsightsCover: View {
    let url: URL?
    let referer: URL?
    let slug: String?
    let shown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.compositor) private var compositor
    @State private var onScreen = false

    private enum Layout {
        static let tilt: Double = -6
        static let flip: Double = -100
        static let drop: CGFloat = 90
        static let perspective: CGFloat = 0.5
    }

    var body: some View {
        InsightsCoverLayer(
            url: url,
            modifier: AnyModifier.cover(slug: slug, registry: compositor.registry, referer: referer),
            running: InsightsCoverMotion.isRunning(
                shown: shown, reduceMotion: reduceMotion, onScreen: onScreen),
            reduceMotion: reduceMotion
        )
        .frame(width: InsightsCoverMotion.size.width, height: InsightsCoverMotion.size.height)
        .onScreenChange { onScreen = $0 }
        .rotation3DEffect(
            .degrees(shown || reduceMotion ? 0 : Layout.flip),
            axis: (x: 0, y: 1, z: 0), perspective: Layout.perspective)
        .rotationEffect(.degrees(shown ? Layout.tilt : Layout.tilt * 3))
        .offset(y: shown || reduceMotion ? 0 : Layout.drop)
        .opacity(shown ? 1 : 0)
        .shadow(color: .black.opacity(0.4), radius: 24, y: 14)
        .animation(.spring(duration: 0.9, bounce: 0.35), value: shown)
        .accessibilityHidden(true)
    }
}

private struct InsightsCoverLayer: UIViewRepresentable {
    let url: URL?
    let modifier: AnyModifier
    let running: Bool
    let reduceMotion: Bool

    func makeUIView(context: Context) -> InsightsCoverView {
        InsightsCoverView(frame: CGRect(origin: .zero, size: InsightsCoverMotion.size))
    }

    func updateUIView(_ view: InsightsCoverView, context: Context) {
        view.configure(url: url, modifier: modifier, scale: context.environment.displayScale)
        view.setReduceMotion(reduceMotion)
        view.setRunning(running)
    }

    static func dismantleUIView(_ view: InsightsCoverView, coordinator: ()) {
        view.stop()
    }
}

final class InsightsCoverView: UIView {
    struct Setup: Equatable {
        let url: URL?
        let scale: CGFloat
    }

    let card = UIView()
    let placeholder = UIView()
    let image = UIImageView()
    let missing = UIImageView()
    let glare = CAGradientLayer()
    let shimmerMask = CAGradientLayer()
    private(set) var loading = false
    private var reduceMotion = false
    private var setup: Setup?
    private var task: DownloadTask?
    private var requested = false
    private var running = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false

        var perspective = CATransform3DIdentity
        perspective.m34 = InsightsCoverMotion.perspective
        layer.sublayerTransform = perspective

        card.frame = CGRect(origin: .zero, size: InsightsCoverMotion.size)
        card.layer.cornerRadius = InsightsCoverMotion.radius
        card.clipsToBounds = true
        addSubview(card)

        placeholder.frame = card.bounds
        placeholder.backgroundColor = UIColor.label.withAlphaComponent(InsightsCoverMotion.fillOpacity)
        card.addSubview(placeholder)

        shimmerMask.frame = card.bounds
        shimmerMask.colors = [
            UIColor.black.withAlphaComponent(InsightsCoverMotion.shimmerFloor).cgColor,
            UIColor.black.cgColor,
            UIColor.black.withAlphaComponent(InsightsCoverMotion.shimmerFloor).cgColor,
        ]
        shimmerMask.startPoint = InsightsCoverMotion.shimmerStarts[0]
        shimmerMask.endPoint = InsightsCoverMotion.shimmerEnds[0]

        image.frame = card.bounds
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        card.addSubview(image)

        missing.image = UIImage(
            systemName: "photo",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 28))
        missing.tintColor = .tertiaryLabel
        missing.contentMode = .center
        missing.frame = card.bounds
        missing.isHidden = true
        card.addSubview(missing)

        glare.colors = [
            UIColor.clear.cgColor,
            UIColor.white.withAlphaComponent(InsightsCoverMotion.glareOpacity).cgColor,
            UIColor.clear.cgColor,
        ]
        glare.startPoint = CGPoint(x: 0, y: 0.5)
        glare.endPoint = CGPoint(x: 1, y: 0.5)
        glare.bounds = CGRect(
            x: 0, y: 0, width: InsightsCoverMotion.glareWidth, height: InsightsCoverMotion.glareHeight)
        glare.position = CGPoint(x: InsightsCoverMotion.glareStart, y: InsightsCoverMotion.size.height / 2)
        glare.transform = CATransform3DMakeRotation(InsightsCoverMotion.glareAngle, 0, 0, 1)
        glare.compositingFilter = "plusL"
        card.layer.addSublayer(glare)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setReduceMotion(_ reduceMotion: Bool) {
        guard reduceMotion != self.reduceMotion else { return }
        self.reduceMotion = reduceMotion
        restart()
    }

    func configure(url: URL?, modifier: AnyModifier, scale: CGFloat) {
        let next = Setup(url: url, scale: scale)
        guard next != setup else { return }
        setup = next

        stop()
        image.image = nil
        missing.isHidden = url != nil
        loading = url != nil
        guard let url else {
            restart()
            return
        }
        task = KingfisherManager.shared.retrieveImage(
            with: url,
            options: [
                .requestModifier(modifier),
                .processor(CoverDownsampler(size: InsightsCoverMotion.size, mode: .fill)),
                .scaleFactor(scale),
                .backgroundDecode,
            ]
        ) { [weak self] result in
            Task { @MainActor in
                guard let self, self.setup == next else { return }
                switch result {
                case .success(let value): self.finishLoading(value.image)
                case .failure: self.finishLoading(nil)
                }
            }
        }
        restart()
    }

    func finishLoading(_ image: UIImage?) {
        loading = false
        if let image {
            self.image.image = image
        } else {
            missing.isHidden = false
        }
        restart()
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    func setRunning(_ running: Bool) {
        requested = running
        apply()
    }

    private func apply() {
        let next = requested && window != nil
        guard next != running else { return }
        running = next
        restart()
    }

    private func restart() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        card.layer.removeAllAnimations()
        glare.removeAllAnimations()
        glare.position.x = InsightsCoverMotion.glareStart
        shimmerMask.removeAllAnimations()
        if loading && !reduceMotion {
            placeholder.layer.mask = shimmerMask
            placeholder.alpha = 1
        } else if loading {
            placeholder.layer.mask = nil
            placeholder.alpha = InsightsCoverMotion.shimmerDim
        } else {
            placeholder.layer.mask = nil
            placeholder.alpha = 1
        }
        if running {
            let now = Date.timeIntervalSinceReferenceDate
            for (key, animation) in InsightsCoverMotion.swayAnimations(now: now) {
                card.layer.add(animation, forKey: key)
            }
            glare.add(InsightsCoverMotion.glareAnimation(now: now), forKey: "glare")
            if loading && !reduceMotion {
                for (key, animation) in InsightsCoverMotion.shimmerAnimations(now: now) {
                    shimmerMask.add(animation, forKey: key)
                }
            }
        }
        CATransaction.commit()
    }
}
