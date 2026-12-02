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

    private enum Layout {
        static let width: CGFloat = 170
        static let height: CGFloat = 244
        static let radius: CGFloat = 14
        static let tilt: Double = -6
        static let flip: Double = -100
        static let drop: CGFloat = 90
        static let sway: Double = 7
        static let perspective: CGFloat = 0.5
        static let glarePeriod: TimeInterval = 4.5
        static let glareSweep = 0.35
        static let glareWidth: CGFloat = 0.4
        static let glareOpacity: Double = 0.45
        static let glareAngle: Double = 20
        static let coverSample = CGSize(width: width, height: height)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: reduceMotion || !shown)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let swaying = !reduceMotion && shown

            CoverImage(url: url, referer: referer, slug: slug, decode: .fill(Layout.coverSample))
                .frame(width: Layout.width, height: Layout.height)
                .overlay { Glare(time) }
                .clipShape(.rect(cornerRadius: Layout.radius))
                .rotation3DEffect(
                    .degrees(swaying ? sin(time * 0.8) * Layout.sway : 0),
                    axis: (x: 0, y: 1, z: 0), perspective: Layout.perspective)
                .rotation3DEffect(
                    .degrees(swaying ? cos(time * 0.6) * Layout.sway / 2 : 0),
                    axis: (x: 1, y: 0, z: 0), perspective: Layout.perspective)
        }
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

    private func Glare(_ time: Double) -> some View {
        let phase = time.truncatingRemainder(dividingBy: Layout.glarePeriod) / Layout.glarePeriod
        let sweep = min(phase / Layout.glareSweep, 1)

        return GeometryReader { geo in
            let band = geo.size.width * Layout.glareWidth
            LinearGradient(
                colors: [.clear, .white.opacity(Layout.glareOpacity), .clear],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: band, height: geo.size.height * 1.6)
            .rotationEffect(.degrees(Layout.glareAngle))
            .offset(x: -band * 1.5 + sweep * (geo.size.width + band * 3), y: -geo.size.height * 0.3)
        }
        .blendMode(.plusLighter)
        .opacity(shown && !reduceMotion ? 1 : 0)
    }
}

private struct InsightsCoverLayer: UIViewRepresentable {
    let url: URL?
    let modifier: AnyModifier
    let running: Bool

    func makeUIView(context: Context) -> InsightsCoverView {
        InsightsCoverView(frame: CGRect(origin: .zero, size: InsightsCoverMotion.size))
    }

    func updateUIView(_ view: InsightsCoverView, context: Context) {
        view.configure(url: url, modifier: modifier, scale: context.environment.displayScale)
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
    let image = UIImageView()
    let missing = UIImageView()
    let glare = CAGradientLayer()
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
        card.backgroundColor = UIColor.label.withAlphaComponent(0.1)
        addSubview(card)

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

    func configure(url: URL?, modifier: AnyModifier, scale: CGFloat) {
        let next = Setup(url: url, scale: scale)
        guard next != setup else { return }
        setup = next

        stop()
        image.image = nil
        missing.isHidden = url != nil
        guard let url else { return }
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
                switch result {
                case .success(let value): self?.image.image = value.image
                case .failure: self?.missing.isHidden = false
                }
            }
        }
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
        if running {
            let now = Date.timeIntervalSinceReferenceDate
            for (key, animation) in InsightsCoverMotion.swayAnimations(now: now) {
                card.layer.add(animation, forKey: key)
            }
            glare.add(InsightsCoverMotion.glareAnimation(now: now), forKey: "glare")
        }
        CATransaction.commit()
    }
}
