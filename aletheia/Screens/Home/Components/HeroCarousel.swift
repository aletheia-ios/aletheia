//
//  HeroCarousel.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import SwiftUI
import Tagged

struct HeroCarousel: View {
    let entries: [HomeViewModel.ContinueEntry]
    var obscured: Bool = false
    var onContinue: (HomeViewModel.ContinueEntry) -> Void = { _ in }
    var onDetails: (HomeViewModel.ContinueEntry) -> Void = { _ in }

    @Environment(\.dimensions) private var dimensions

    @State private var slot: Slot?
    @State private var advance: Task<Void, Never>?
    @State private var settles = 0

    private enum Layout {
        static let chipFill: Double = 0.14
        static let chipBorder: Double = 0.22
        static let hairline: Double = 0.14
        static let hairlineWidth: CGFloat = 0.5
        static let dot: CGFloat = 4
        static let activeDot: CGFloat = 12
        static let idleDot: Double = 0.45
    }

    private enum Timing {
        static let interval: Duration = .seconds(5)
    }

    private enum Slot: Hashable {
        case head
        case real(Int)
        case tail
    }

    private var ring: [(slot: Slot, entry: HomeViewModel.ContinueEntry)] {
        guard entries.count > 1 else {
            return entries.first.map { [(.real(0), $0)] } ?? []
        }

        var out: [(Slot, HomeViewModel.ContinueEntry)] = []
        if let last = entries.last { out.append((.head, last)) }
        out += entries.enumerated().map { (.real($0.offset), $0.element) }
        if let first = entries.first { out.append((.tail, first)) }
        return out
    }

    private var current: Int {
        switch slot {
        case .real(let index): min(index, max(entries.count - 1, 0))
        case .head: max(entries.count - 1, 0)
        case .tail, .none: 0
        }
    }

    var body: some View {
        if entries.isEmpty {
            EmptyView()
        } else {
            GeometryReader { geometry in
                Rail(width: geometry.size.width)
            }
            .frame(height: HeroCard.panelHeight)
            .overlay(alignment: .bottom) { Footer }
            .sensoryFeedback(.selection, trigger: settles)
            .onAppear {
                var snap = Transaction()
                snap.disablesAnimations = true
                withTransaction(snap) { slot = .real(0) }
                schedule()
            }
            .onDisappear { advance?.cancel() }
            .onChange(of: entries.count) {
                slot = .real(0)
                schedule()
            }
        }
    }
}

extension HeroCarousel {
    fileprivate func Rail(width: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(ring, id: \.slot) { item in
                    ZStack {
                        HeroCard(
                            entry: item.entry,
                            obscured: obscured && item.entry.adult,
                            onContinue: { onContinue(item.entry) }
                        )
                        .frame(width: width, height: HeroCard.panelHeight)
                    }
                    .containerRelativeFrame(.horizontal)
                    .clipped()
                    .contentShape(.rect)
                    .allowsHitTesting(item.slot == slot)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $slot)
        .onScrollPhaseChange { old, phase in
            settle(from: old, to: phase)
        }
    }

}

extension HeroCarousel {
    fileprivate var Footer: some View {
        VStack(spacing: dimensions.spacing.space8) {
            Rectangle()
                .fill(.primary.opacity(Layout.hairline))
                .frame(height: Layout.hairlineWidth)

            HStack {
                Button(action: { onDetails(entries[current]) }) {
                    HStack(spacing: dimensions.spacing.space8) {
                        Image(systemName: "info.circle")
                            .font(.subheadline.weight(.semibold))
                        Text("Details")
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, dimensions.spacing.space12)
                    .padding(.vertical, dimensions.spacing.space8)
                    .background(.primary.opacity(Layout.chipFill), in: .capsule)
                    .overlay {
                        Capsule().strokeBorder(
                            .primary.opacity(Layout.chipBorder), lineWidth: Layout.hairlineWidth)
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)

                Spacer()

                if entries.count > 1 {
                    Dots
                }
            }
            .frame(height: dimensions.size.control)
        }
        .padding(.horizontal, dimensions.spacing.space24)
    }

    fileprivate var Dots: some View {
        HStack(spacing: dimensions.spacing.space4) {
            ForEach(entries.indices, id: \.self) { index in
                let active = index == current

                Capsule()
                    .fill(.primary.opacity(active ? 1 : Layout.idleDot))
                    .frame(width: active ? Layout.activeDot : Layout.dot, height: Layout.dot)
            }
        }
        .animation(.snappy, value: current)
        .accessibilityHidden(true)
    }

    fileprivate func settle(from old: ScrollPhase, to phase: ScrollPhase) {
        guard phase == .idle else {
            if phase == .tracking || phase == .interacting { advance?.cancel() }
            return
        }

        switch slot {
        case .head: slot = .real(max(entries.count - 1, 0))
        case .tail: slot = .real(0)
        default: break
        }

        if old == .tracking || old == .interacting || old == .decelerating {
            settles += 1
            schedule()
        }
    }

    fileprivate func schedule() {
        advance?.cancel()
        guard entries.count > 1 else { return }

        advance = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: Timing.interval)
                guard !Task.isCancelled else { break }
                step()
            }
        }
    }

    fileprivate func step() {
        guard entries.count > 1 else { return }

        let next: Slot =
            switch slot {
            case .real(let index): index + 1 < entries.count ? .real(index + 1) : .tail
            case .head, .tail, .none: .real(0)
            }

        withAnimation(.snappy) { slot = next }
    }
}
