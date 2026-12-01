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
    @State private var clock = SourceHeroMotion.Clock()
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
        .onScreenChange { onScreen in
            if onScreen {
                clock.resume(at: .now)
            } else {
                clock.pause(at: .now)
            }
            running = onScreen
        }
    }

    private var phase: LoadPhase {
        if !entries.isEmpty { .content } else if isLoading { .pending } else { .empty }
    }

    @ViewBuilder
    private var Background: some View {
        if !entries.isEmpty, width > 0 {
            let strip = coverWidth * CGFloat(entries.count)

            CoverStrip(
                entries: entries, source: source, coverWidth: coverWidth,
                height: Layout.heroHeight,
                copies: SourceHeroMotion.copies(strip: strip, width: width)
            )
            .fixedSize()
            .modifier(Drift(clock: clock, cycle: cycleDuration, strip: strip, running: running))
            .frame(width: width, height: Layout.heroHeight, alignment: .leading)
            .clipped()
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
}

private final class CoverWallView: UIView {
    private let strip = UIView()
    private var covers: [URL?] = []
    private var coverWidth: CGFloat = 0
    private var width: CGFloat = 0
    private var cycle: TimeInterval = 1
    private var clock = SourceHeroMotion.Clock()
    private var running = false

    private var stripWidth: CGFloat { coverWidth * CGFloat(covers.count) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        addSubview(strip)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(
        covers: [URL?], source: Source, coverWidth: CGFloat, width: CGFloat, height: CGFloat,
        cycle: TimeInterval, scale: CGFloat
    ) {
        if covers == self.covers, coverWidth == self.coverWidth, width == self.width,
            cycle == self.cycle
        {
            return
        }
        self.covers = covers
        self.coverWidth = coverWidth
        self.width = width
        self.cycle = cycle

        strip.subviews.forEach { $0.removeFromSuperview() }
        let sets = SourceHeroMotion.copies(strip: stripWidth, width: width)
        strip.frame = CGRect(x: -stripWidth, y: 0, width: stripWidth * CGFloat(sets), height: height)
        for slot in 0..<(covers.count * sets) {
            let imageView = UIImageView(
                frame: CGRect(x: CGFloat(slot) * coverWidth, y: 0, width: coverWidth, height: height))
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.kf.setImage(
                with: covers[slot % covers.count],
                options: [
                    .requestModifier(AnyModifier.cover(source)),
                    .processor(
                        CoverDownsampler(
                            size: CGSize(width: coverWidth, height: height), mode: .fill)),
                    .scaleFactor(scale),
                    .backgroundDecode,
                ])
            strip.addSubview(imageView)
        }
        restart()
    }

    func setRunning(_ running: Bool) {
        guard running != self.running else { return }
        self.running = running
        if running {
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
            SourceHeroMotion.offset(played: played, cycle: cycle, strip: stripWidth),
            forKeyPath: "transform.translation.x")
        if running, stripWidth > 0 {
            let drift = CAKeyframeAnimation(keyPath: "transform.translation.x")
            drift.values = SourceHeroMotion.driftValues(strip: stripWidth)
            drift.duration = cycle
            drift.repeatCount = .infinity
            drift.timeOffset = played
            drift.isRemovedOnCompletion = false
            drift.preferredFrameRateRange = SourceHeroMotion.frameRate
            strip.layer.add(drift, forKey: "drift")

            let breathe = CAKeyframeAnimation(keyPath: "transform.translation.x")
            breathe.values = SourceHeroMotion.breatheValues(strip: stripWidth)
            breathe.duration = SourceHeroMotion.breathePeriod
            breathe.repeatCount = .infinity
            breathe.timeOffset = played
            breathe.isAdditive = true
            breathe.isRemovedOnCompletion = false
            breathe.preferredFrameRateRange = SourceHeroMotion.frameRate
            strip.layer.add(breathe, forKey: "breathe")
        }
        CATransaction.commit()
    }
}

private struct CoverStrip: View {
    let entries: [SeriesStub]
    let source: Source
    let coverWidth: CGFloat
    let height: CGFloat
    let copies: Int

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<(entries.count * copies), id: \.self) { slot in
                KFImage(entries[slot % entries.count].cover)
                    .requestModifier(AnyModifier.cover(source))
                    .setProcessor(
                        CoverDownsampler(
                            size: CGSize(width: coverWidth, height: height),
                            mode: .fill))
                    .scaleFactor(displayScale)
                    .loadDiskFileSynchronously(false)
                    .backgroundDecode()
                    .resizable()
                    .scaledToFill()
                    .frame(width: coverWidth, height: height)
                    .clipped()
            }
        }
    }
}

private struct Drift: ViewModifier {
    let clock: SourceHeroMotion.Clock
    let cycle: Double
    let strip: CGFloat
    let running: Bool

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: SourceHeroMotion.frame, paused: !running)) { timeline in
            let progress = SourceHeroMotion.progress(
                played: clock.elapsed(at: timeline.date), cycle: cycle)

            content.offset(x: SourceHeroMotion.shift(progress: progress, strip: strip))
        }
    }
}

enum SourceHeroMotion {
    private static let easing: Double = 0.3
    private static let breatheRate: Double = 0.3
    private static let breatheAmplitude: Double = 0.015
    private static let linearFactor: Double = 0.7
    static let frame: TimeInterval = 1.0 / 30
    static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
    static let keyframes = 60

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

    static func shift(progress: Double, strip: CGFloat) -> CGFloat {
        guard strip > 0 else { return 0 }
        let fraction = progress - floor(progress)
        return -strip * CGFloat(fraction)
    }

    static func copies(strip: CGFloat, width: CGFloat) -> Int {
        guard strip > 0 else { return 0 }
        return Int((width / strip).rounded(.up)) + 2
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
