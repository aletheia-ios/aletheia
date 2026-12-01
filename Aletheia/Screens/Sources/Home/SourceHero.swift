//
//  SourceHero.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Kingfisher
import SwiftUI

struct SourceHero: View {
    let source: Source
    let record: SourceRecord?
    let entries: [SeriesStub]
    let isLoading: Bool
    var onTitleVisibility: (Bool) -> Void = { _ in }

    @Environment(\.dimensions) private var dimensions
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @State private var width: CGFloat = 0
    @State private var appeared = false
    @State private var scrolledOn = true
    @State private var clock = Motion.Clock()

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
        static let visibleThreshold: Double = 0.01
    }

    enum Motion {
        static let easing: Double = 0.3
        static let breatheRate: Double = 0.3
        static let breatheAmplitude: Double = 0.015
        static let linearFactor: Double = 0.7
        static let frame: TimeInterval = 1.0 / 30

        static func progress(played: TimeInterval, cycle: TimeInterval) -> Double {
            let linear = played.truncatingRemainder(dividingBy: cycle) / cycle
            let eased = (1 - cos(linear * .pi)) / 2 * easing
            let breathe = sin(played * breatheRate) * breatheAmplitude
            return linear * linearFactor + eased + breathe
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
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
        .onScrollVisibilityChange(threshold: Layout.visibleThreshold) { scrolledOn = $0 }
        .onChange(of: running, initial: true) { _, isRunning in
            if isRunning {
                clock.resume(at: .now)
            } else {
                clock.pause(at: .now)
            }
        }
    }

    private var running: Bool {
        appeared && scrolledOn && scenePhase == .active
    }

    private var phase: LoadPhase {
        if !entries.isEmpty { .content } else if isLoading { .pending } else { .empty }
    }

    @ViewBuilder
    private var Background: some View {
        if !entries.isEmpty, width > 0 {
            TimelineView(.animation(minimumInterval: Motion.frame, paused: !running)) { timeline in
                let totalWidth = coverWidth * CGFloat(entries.count)
                let progress = Motion.progress(
                    played: clock.elapsed(at: timeline.date), cycle: cycleDuration)
                let offset = -totalWidth * progress

                Canvas { context, size in
                    for index in 0..<(entries.count * 2) {
                        let x = CGFloat(index) * coverWidth + offset
                        let wrapped = x < -coverWidth ? x + totalWidth * 2 : x
                        guard wrapped > -coverWidth, wrapped < size.width + coverWidth else {
                            continue
                        }
                        if let symbol = context.resolveSymbol(id: index % entries.count) {
                            context.draw(
                                symbol, at: CGPoint(x: wrapped + coverWidth / 2, y: size.height / 2)
                            )
                        }
                    }
                } symbols: {
                    ForEach(entries.indices, id: \.self) { index in
                        KFImage(entries[index].cover)
                            .requestModifier(AnyModifier.cover(source))
                            .setProcessor(
                                CoverDownsampler(
                                    size: CGSize(width: coverWidth, height: Layout.heroHeight),
                                    mode: .fill))
                            .scaleFactor(displayScale)
                            .loadDiskFileSynchronously(false)
                            .backgroundDecode()
                            .resizable()
                            .scaledToFill()
                            .frame(width: coverWidth, height: Layout.heroHeight)
                            .clipped()
                            .tag(index)
                    }
                }
                .overlay(Color.black.opacity(Layout.overlayDim))
            }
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
