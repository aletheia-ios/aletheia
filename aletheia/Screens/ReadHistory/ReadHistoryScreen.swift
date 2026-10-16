//
//  ReadHistoryScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct ReadHistoryScreen: View {
    let seriesId: SeriesRecord.ID
    let seriesTitle: String
    let readCount: Int
    let totalCount: Int

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var vm: ReadHistoryViewModel?
    @State private var progress: Double = 0
    @State private var lifted = false
    @State private var rolled = false

    private enum Layout {
        static let rollDuration: TimeInterval = 1.1
        static let rollLift: CGFloat = 1.05
        static let snapDuration: TimeInterval = 0.32
        static let snapBounce: Double = 0.3
        static let barHeight: CGFloat = 4
        static let trackOpacity: Double = 0.15
        static let skeletonOpacity: Double = 0.1
        static let skeletonRows = 5
        static let skeletonRowHeight: CGFloat = 64
        static let skeletonHeroWidth: CGFloat = 220
        static let skeletonHeroHeight: CGFloat = 36
        static let skeletonChartHeight: CGFloat = 140
    }

    private var phase: LoadPhase {
        guard let vm else { return .pending }
        if vm.failure != nil { return .failed }
        if vm.isLoading, vm.days.isEmpty { return .pending }
        return vm.days.isEmpty ? .empty : .content
    }

    var body: some View {
        ZStack {
            switch phase {
            case .content:
                if let vm { Content(vm).transition(.opacity) }
            case .empty:
                Empty.transition(.opacity)
            case .failed:
                if let vm, let failure = vm.failure {
                    Unavailable(failure, vm: vm).transition(.opacity)
                }
            default:
                Skeleton.transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .endsInterval(.readHistoryOpen, when: phase != .pending)
        .navigationTitle("Read History")
        .navigationSubtitle(seriesTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model =
                vm
                ?? ReadHistoryViewModel(
                    database: compositor.database, seriesId: seriesId,
                    readCount: readCount, totalCount: totalCount)
            vm = model
            model.observe()
        }
    }

    private func Content(_ vm: ReadHistoryViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space32) {
                Hero(vm)
                ReadHistoryRhythm(
                    rhythm: vm.rhythm,
                    heat: vm.heat,
                    days: vm.days,
                    summary: vm.summary,
                    progress: progress,
                    lifted: lifted
                )
                ReadHistoryRail(
                    days: vm.days,
                    outlook: vm.outlook,
                    since: vm.summary.since,
                    totalCount: totalCount
                )
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollIndicators(.hidden)
        .task { roll() }
    }

    private func roll() {
        guard !rolled else { return }
        rolled = true

        guard !reduceMotion else {
            progress = 1
            return
        }

        CountUpHaptic.play(duration: Layout.rollDuration)
        withAnimation(.easeOut(duration: Layout.rollDuration)) {
            progress = 1
            lifted = true
        } completion: {
            withAnimation(.snappy(duration: Layout.snapDuration, extraBounce: Layout.snapBounce)) {
                lifted = false
            }
        }
    }

    private func Hero(_ vm: ReadHistoryViewModel) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Group {
                if readCount == 0 {
                    Text("Just getting started")
                } else {
                    HeroCount(value: Double(readCount) * progress, total: totalCount)
                }
            }
            .font(.largeTitle)
            .fontWeight(.bold)

            if totalCount > 0 {
                Bar(
                    fraction: Double(min(readCount, totalCount)) / Double(totalCount) * progress,
                    tint: vm.outlook == .caughtUp ? Palette.success : Palette.brand
                )
            }

            Summary(vm.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .scaleEffect(lifted ? Layout.rollLift : 1, anchor: .leading)
    }

    private func Bar(fraction: Double, tint: Color) -> some View {
        Capsule()
            .fill(.primary.opacity(Layout.trackOpacity))
            .frame(height: Layout.barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(tint)
                        .frame(width: geo.size.width * fraction)
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func Summary(_ summary: ReadHistoryViewModel.Summary) -> some View {
        let time = ReadingFormat.duration(summary.seconds)

        if let since = summary.since {
            Text(
                "\(time) over ^[\(summary.sessions) session](inflect: true) · since \(since.formatted(date: .abbreviated, time: .omitted))"
            )
        } else {
            Text("\(time) over ^[\(summary.sessions) session](inflect: true)")
        }
    }

    private var Empty: some View {
        ContentUnavailableView(
            "No Reading Yet",
            systemImage: "book",
            description: Text("Time you spend reading this series shows up here, along with how far you've got.")
        )
    }

    private func Unavailable(_ failure: Failure, vm: ReadHistoryViewModel) -> some View {
        ContentUnavailableView {
            Label(failure.title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") { vm.retry() }
                    .buttonStyle(.glassProminent)
            }
        }
    }

    private var Skeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
                RoundedRectangle(cornerRadius: dimensions.radius.radius8)
                    .fill(.primary.opacity(Layout.skeletonOpacity))
                    .frame(width: Layout.skeletonHeroWidth, height: Layout.skeletonHeroHeight)

                RoundedRectangle(cornerRadius: dimensions.radius.radius12)
                    .fill(.primary.opacity(Layout.skeletonOpacity))
                    .frame(height: Layout.skeletonChartHeight)

                ForEach(0..<Layout.skeletonRows, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: dimensions.radius.radius12)
                        .fill(.primary.opacity(Layout.skeletonOpacity))
                        .frame(height: Layout.skeletonRowHeight)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HeroCount: View, Animatable {
    var value: Double
    let total: Int

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        let count = Int(value.rounded())

        Group {
            if total > 0 {
                Text("Chapter \(count) of \(total)")
            } else {
                Text("Chapter \(count)")
            }
        }
        .monospacedDigit()
        .contentTransition(.numericText())
    }
}
