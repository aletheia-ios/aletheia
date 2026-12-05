//
//  SourceHero.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Kingfisher
import SwiftUI
import UIKit

struct SourceHero: View {
    let source: Source
    let record: SourceRecord?
    let entries: [SeriesStub]
    let isLoading: Bool
    var onTitleVisibility: (Bool) -> Void = { _ in }

    @Environment(\.dimensions) private var dimensions
    @State private var width: CGFloat = 0
    @State private var running = false

    private enum Layout {
        static let heroHeight: CGFloat = 400
        static let coverWidthDivisor: CGFloat = 2.5
        static let cycleDurationPerEntry: Double = 5.0
        static let iconSize: CGFloat = 60
        static let iconScale: CGFloat = 1.0
        static let overlayDim: Double = 0.15
        static let shadowOpacity: Double = 0.5
        static let shadowRadius: CGFloat = 8
        static let shadowY: CGFloat = 4
        static let pillFill: Double = 0.15
        static let pillText: Double = 0.85
    }

    private var coverWidth: CGFloat { max(width, 1) / Layout.coverWidthDivisor }
    private var cycleDuration: Double {
        Double(max(entries.count, 1)) * Layout.cycleDurationPerEntry
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Background

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .canvas.opacity(0.3), location: 0.4),
                    .init(color: .canvas.opacity(0.7), location: 0.8),
                    .init(color: .canvas, location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            Overlay
        }
        .frame(height: Layout.heroHeight)
        .frame(maxWidth: .infinity)
        .clipped()
        .animation(.settle, value: phase)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        .onScreenChange { running = $0 }
    }

    private var phase: LoadPhase {
        if !entries.isEmpty { .content } else if isLoading { .pending } else { .empty }
    }

    @ViewBuilder
    private var Background: some View {
        if !entries.isEmpty, width > 0 {
            CoverWall(
                covers: entries.map(\.cover), source: source, coverWidth: coverWidth,
                width: width, height: Layout.heroHeight, cycle: cycleDuration, running: running
            )
            .frame(width: width, height: Layout.heroHeight)
            .overlay(Color.black.opacity(Layout.overlayDim))
            .allowsHitTesting(false)
            .transition(.opacity)
        } else if isLoading {
            Rectangle().fill(.surface)
                .shimmer()
                .accessibilityHidden(true)
                .transition(.opacity)
        } else {
            Rectangle().fill(Color.surface.opacity(0.3))
                .transition(.opacity)
        }
    }

    private var Overlay: some View {
        HStack(alignment: .center, spacing: dimensions.spacing.space20) {
            SourceIcon(
                source.descriptor.icon, size: Layout.iconSize,
                cornerRadius: dimensions.radius.radius12
            )
            .scaleEffect(Layout.iconScale)
            .shadow(
                color: .black.opacity(Layout.shadowOpacity), radius: Layout.shadowRadius,
                y: Layout.shadowY
            )
            .opacity(record?.disabled == true ? 0.5 : 1)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                HStack(spacing: dimensions.spacing.space8) {
                    Text(source.descriptor.name)
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .layoutPriority(1)
                        .onGeometryChange(for: Bool.self) {
                            $0.frame(in: .named(SourceHomeScreen.safeArea)).maxY > 0
                        } action: {
                            onTitleVisibility($0)
                        }

                    if let installed = record?.installedDate {
                        LiveRelative(date: installed) { relative in
                            Fitted(facts + ["Installed \(relative)"])
                        }
                    } else {
                        Fitted(facts)
                    }
                }

                Text(source.descriptor.description)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(3)
                    .truncationMode(.tail)
            }

            Spacer()
        }
        .padding(.horizontal, dimensions.screenMargin)
    }

    private func Fitted(_ facts: [String]) -> some View {
        ViewThatFits(in: .horizontal) {
            Pills(facts)
            Pills(Array(facts.prefix(2)))
            Pills(Array(facts.prefix(1)))
        }
    }

    private func Pills(_ facts: [String]) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            ForEach(facts, id: \.self) { fact in
                Text(fact)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.white.opacity(Layout.pillText))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, dimensions.spacing.space8)
                    .padding(.vertical, dimensions.spacing.space2)
                    .background(.white.opacity(Layout.pillFill), in: .capsule)
            }
        }
    }

    private var facts: [String] {
        let installed = record?.displayedVersion ?? ""
        let version = installed.isEmpty ? source.descriptor.displayedVersion : installed
        var facts = version.isEmpty ? [] : ["v\(version)"]

        let codes = source.descriptor.languages
        if let first = codes.first {
            facts.append(
                codes.count == 1 ? first.displayName : "\(first.displayName) +\(codes.count - 1)")
        } else {
            facts.append("All languages")
        }
        return facts
    }
}

private struct CoverWall: UIViewRepresentable {
    let covers: [URL?]
    let source: Source
    let coverWidth: CGFloat
    let width: CGFloat
    let height: CGFloat
    let cycle: TimeInterval
    let running: Bool

    func makeUIView(context: Context) -> CoverWallView {
        CoverWallView(frame: .zero)
    }

    func updateUIView(_ view: CoverWallView, context: Context) {
        view.configure(
            covers: covers, source: source, coverWidth: coverWidth, width: width, height: height,
            cycle: cycle, scale: context.environment.displayScale)
        view.setRunning(running)
    }

    static func dismantleUIView(_ view: CoverWallView, coordinator: ()) {
        view.stop()
    }
}

final class CoverWallView: UIView {
    struct Setup: Equatable {
        let covers: [URL?]
        let sourceSlug: String
        let coverWidth: CGFloat
        let width: CGFloat
        let height: CGFloat
        let scale: CGFloat
        let cycle: TimeInterval
    }

    let strip = UIView()
    private var setup: Setup?
    private var tasks: [DownloadTask] = []
    private var clock = SourceHeroMotion.Clock()
    private var requested = false
    private var running = false

    private var stripWidth: CGFloat {
        guard let setup else { return 0 }
        return setup.coverWidth * CGFloat(setup.covers.count)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        addSubview(strip)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        covers: [URL?], source: Source, coverWidth: CGFloat, width: CGFloat, height: CGFloat,
        cycle: TimeInterval, scale: CGFloat
    ) {
        let next = Setup(
            covers: covers, sourceSlug: source.descriptor.slug, coverWidth: coverWidth,
            width: width, height: height, scale: scale, cycle: cycle)
        guard next != setup else { return }
        setup = next

        stop()
        for subview in strip.subviews {
            subview.removeFromSuperview()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strip.layer.removeAllAnimations()
        strip.layer.transform = CATransform3DIdentity
        let sets = SourceHeroMotion.copies(strip: stripWidth, width: width)
        strip.frame = CGRect(
            x: -stripWidth, y: 0, width: stripWidth * CGFloat(sets), height: height)
        CATransaction.commit()

        var slots: [[UIImageView]] = Array(repeating: [], count: covers.count)
        for slot in 0..<(covers.count * sets) {
            let imageView = UIImageView(
                frame: CGRect(
                    x: CGFloat(slot) * coverWidth, y: 0, width: coverWidth, height: height))
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            slots[slot % covers.count].append(imageView)
            strip.addSubview(imageView)
        }
        for index in covers.indices {
            guard let url = covers[index] else { continue }
            let views = slots[index]
            let task = KingfisherManager.shared.retrieveImage(
                with: url,
                options: [
                    .requestModifier(AnyModifier.cover(source)),
                    .processor(
                        CoverDownsampler(
                            size: CGSize(width: coverWidth, height: height), mode: .fill)),
                    .scaleFactor(scale),
                    .backgroundDecode,
                ]
            ) { result in
                Task { @MainActor in
                    guard case .success(let value) = result else { return }
                    for view in views {
                        view.image = value.image
                    }
                }
            }
            if let task {
                tasks.append(task)
            }
        }
        restart()
    }

    func stop() {
        for task in tasks {
            task.cancel()
        }
        tasks.removeAll()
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
        if next {
            clock.resume(at: .now)
        } else {
            clock.pause(at: .now)
        }
        restart()
    }

    private func restart() {
        let played = clock.elapsed(at: .now)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strip.layer.removeAllAnimations()
        strip.layer.setValue(
            SourceHeroMotion.offset(played: played, cycle: setup?.cycle ?? 1, strip: stripWidth),
            forKeyPath: SourceHeroMotion.keyPath)
        if running, stripWidth > 0 {
            for (key, animation) in SourceHeroMotion.animations(
                strip: stripWidth, cycle: setup?.cycle ?? 1, played: played)
            {
                strip.layer.add(animation, forKey: key)
            }
        }
        CATransaction.commit()
    }
}

enum SourceHeroMotion {
    private static let easing: Double = 0.3
    private static let breatheRate: Double = 0.3
    static let breatheAmplitude: Double = 0.015
    private static let linearFactor: Double = 0.7
    static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
    static let keyframes = 60
    static let keyPath = "transform.translation.x"

    static func drift(_ linear: Double) -> Double {
        linear * linearFactor + (1 - cos(linear * .pi)) / 2 * easing
    }

    static func breathe(played: TimeInterval) -> Double {
        sin(played * breatheRate) * breatheAmplitude
    }

    static var breathePeriod: TimeInterval { 2 * .pi / breatheRate }

    static func progress(played: TimeInterval, cycle: TimeInterval) -> Double {
        drift(played.truncatingRemainder(dividingBy: cycle) / cycle) + breathe(played: played)
    }

    static func offset(played: TimeInterval, cycle: TimeInterval, strip: CGFloat) -> CGFloat {
        -strip * CGFloat(progress(played: played, cycle: cycle))
    }

    static func driftValues(strip: CGFloat) -> [CGFloat] {
        (0...keyframes).map { k in
            -strip * CGFloat(drift(Double(k) / Double(keyframes)))
        }
    }

    static func breatheValues(strip: CGFloat) -> [CGFloat] {
        (0...keyframes).map { k in
            -strip * CGFloat(breathe(played: breathePeriod * Double(k) / Double(keyframes)))
        }
    }

    static func animations(
        strip: CGFloat, cycle: TimeInterval, played: TimeInterval
    ) -> [String: CAKeyframeAnimation] {
        let drift = CAKeyframeAnimation(keyPath: keyPath)
        drift.values = driftValues(strip: strip)
        drift.duration = cycle
        drift.repeatCount = .infinity
        drift.timeOffset = played
        drift.isRemovedOnCompletion = false
        drift.preferredFrameRateRange = frameRate

        let breathe = CAKeyframeAnimation(keyPath: keyPath)
        breathe.values = breatheValues(strip: strip)
        breathe.duration = breathePeriod
        breathe.repeatCount = .infinity
        breathe.timeOffset = played
        breathe.isAdditive = true
        breathe.isRemovedOnCompletion = false
        breathe.preferredFrameRateRange = frameRate

        return ["drift": drift, "breathe": breathe]
    }

    static func copies(strip: CGFloat, width: CGFloat) -> Int {
        guard strip > 0 else { return 0 }
        return Int((width / strip + breatheAmplitude).rounded(.up)) + 2
    }

    struct Clock: Equatable {
        var played: TimeInterval = 0
        var resumedAt: Date? = nil

        func elapsed(at date: Date) -> TimeInterval {
            guard let resumedAt else { return played }
            return played + max(0, date.timeIntervalSince(resumedAt))
        }

        mutating func resume(at date: Date) {
            guard resumedAt == nil else { return }
            resumedAt = date
        }

        mutating func pause(at date: Date) {
            played = elapsed(at: date)
            resumedAt = nil
        }
    }
}
