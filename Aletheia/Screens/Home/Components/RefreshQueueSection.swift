//
//  RefreshQueueSection.swift
//  Aletheia
//
//  Created by Angelo Carasig on 14/10/2026.
//

import SwiftUI

struct RefreshQueueSection: View {
    let refresh: Compositor.Refresh
    let covers: [Int64: URL]
    let sourceIDs: [Int64: Int64]
    let obscures: (Int64) -> Bool
    var onStop: () -> Void = {}

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Layout {
        static let fillOpacity = 0.05
        static let scrim = 0.4
        static let barHeight: CGFloat = 8
        static let tick: TimeInterval = 0.2
        static let visibleRows = 4.5
        static let fadeStart = 0.8
        static let activeWidth: CGFloat = 48
        static let thumbWidth: CGFloat = 32
        static let coverAspect: CGFloat = 11 / 16
        static let thumbSample = CGSize(width: 96, height: 140)
        static let hourglassPause: TimeInterval = 1.5
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            Summary

            if !refresh.checking.isEmpty {
                CheckingNow(refresh.checking)
            }

            if !refresh.checked.isEmpty {
                JustChecked(refresh.checked)
            }

            if !refresh.queued.isEmpty {
                Waiting(refresh.queued.count)
            }
        }
        .padding(dimensions.spacing.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous))
    }
}

extension RefreshQueueSection {
    fileprivate var Summary: some View {
        let completed = refresh.completed
        let total = refresh.total
        let fraction = total > 0 ? Double(completed) / Double(total) : 0

        return VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            HStack(alignment: .center, spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text(refresh.scope.map { "Checking \($0)" } ?? "Checking your library")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space4) {
                        Text("\(completed)")
                            .font(.title2)
                            .fontWeight(.bold)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(completed)))

                        Text("of \(total) series")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(total)))
                    }
                    .animation(.snappy(duration: Layout.tick), value: completed)
                    .animation(.snappy(duration: Layout.tick), value: total)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button("Stop", systemImage: "stop.fill", action: onStop)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .buttonStyle(.glass)
                    .accessibilityLabel("Stop checking for new chapters")
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.primary.opacity(Layout.fillOpacity))

                    Capsule()
                        .fill(.brand)
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: Layout.barHeight)
            .animation(.snappy, value: fraction)

            Tally
        }
    }

    @ViewBuilder
    fileprivate var Tally: some View {
        let found = refresh.checked.reduce(0) { sum, entry in
            if case .found(let count) = entry.outcome { sum + count } else { sum }
        }
        let failed = refresh.checked.filter { $0.outcome == .failed }.count

        if found > 0 || failed > 0 {
            HStack(spacing: dimensions.spacing.space12) {
                if found > 0 {
                    Label {
                        Text("^[\(found) new chapter](inflect: true)")
                            .contentTransition(.numericText(value: Double(found)))
                    } icon: {
                        Image(systemName: "sparkles")
                            .symbolEffect(.bounce, value: found)
                    }
                    .foregroundStyle(Palette.Tone.brand.text)
                    .transition(.opacity)
                }

                if failed > 0 {
                    NavigationLink {
                        FailuresScreen()
                    } label: {
                        HStack(spacing: dimensions.spacing.space4) {
                            Label {
                                Text("\(failed) couldn't be checked")
                                    .contentTransition(.numericText(value: Double(failed)))
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .symbolEffect(.wiggle, value: failed)
                            }

                            Image(systemName: "arrow.up.right")
                                .font(.caption2)
                                .fontWeight(.bold)
                        }
                        .foregroundStyle(Palette.Tone.danger.text)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the series that couldn't be checked")
                    .transition(.opacity)
                }
            }
            .font(.caption)
            .fontWeight(.medium)
            .monospacedDigit()
            .animation(.snappy(duration: Layout.tick), value: found)
            .animation(.snappy(duration: Layout.tick), value: failed)
            .transition(.opacity)
        }
    }

    fileprivate func Waiting(_ count: Int) -> some View {
        Label {
            Text("\(count) waiting")
                .contentTransition(.numericText(value: Double(count)))
                .animation(.snappy(duration: Layout.tick), value: count)
        } icon: {
            Image(systemName: "hourglass")
                .symbolEffect(
                    .rotate.byLayer, options: .repeat(.periodic(delay: Layout.hourglassPause)),
                    isActive: !reduceMotion)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }
}

extension RefreshQueueSection {
    fileprivate func CheckingNow(_ entries: [Compositor.Refresh.Entry]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Caption("Checking Now")

            HStack(spacing: dimensions.spacing.space8) {
                ForEach(entries) { entry in
                    Cover(entry.id, width: Layout.activeWidth)
                        .overlay {
                            ZStack {
                                Color.black.opacity(Layout.scrim)

                                Spinner(tint: .white)
                                    .font(.footnote)
                            }
                            .clipShape(
                                .rect(cornerRadius: dimensions.radius.radius4, style: .continuous))
                        }
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityLabel(Spoken(entry))
                }
            }
            .animation(
                reduceMotion ? nil : .snappy(duration: Layout.tick), value: entries.map(\.id))

            if let latest = entries.last {
                Text(Title(latest))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    fileprivate func JustChecked(_ entries: [Compositor.Refresh.Entry]) -> some View {
        let spacing = dimensions.spacing.space8
        let row = Layout.thumbWidth / Layout.coverAspect
        let overflows = Double(entries.count) > Layout.visibleRows
        let height = min(Double(entries.count), Layout.visibleRows) * (row + spacing) - spacing

        return VStack(alignment: .leading, spacing: spacing) {
            Caption("Just Checked")

            ScrollView {
                LazyVStack(spacing: spacing) {
                    ForEach(entries.reversed()) { entry in
                        CheckedRow(entry)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .push(from: .top), removal: .opacity))
                    }
                }
            }
            .frame(height: height)
            .animation(reduceMotion ? nil : .snappy(duration: Layout.tick), value: entries.count)
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: overflows ? Layout.fadeStart : 1),
                        .init(color: overflows ? .clear : .black, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom)
            }
        }
    }

    fileprivate func CheckedRow(_ entry: Compositor.Refresh.Entry) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Cover(entry.id, width: Layout.thumbWidth)

            Text(Title(entry))
                .font(.subheadline)
                .fontWeight(.medium)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Spoken(entry))

            Outcome(entry.outcome)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    fileprivate func Outcome(_ outcome: Compositor.Refresh.Entry.Outcome?) -> some View {
        switch outcome {
        case .found(let count):
            Text("\(count) NEW")
                .font(.caption2)
                .fontWeight(.bold)
                .foregroundStyle(Palette.Tone.brand.text)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space2)
                .background(Palette.Tone.brand.subtle, in: .capsule)

        case .failed:
            Label("Failed", systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(Palette.Tone.danger.text)

        case .upToDate, nil:
            Label("Up to date", systemImage: "checkmark")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    fileprivate func Title(_ entry: Compositor.Refresh.Entry) -> String {
        obscures(entry.id) ? BrailleText.encode(entry.title) : entry.title
    }

    fileprivate func Spoken(_ entry: Compositor.Refresh.Entry) -> String {
        obscures(entry.id) ? "Hidden series" : entry.title
    }

    fileprivate func Cover(_ id: Int64, width: CGFloat) -> some View {
        CoverImage(url: covers[id], sourceID: sourceIDs[id], decode: .fit(Layout.thumbSample))
            .obscured(obscures(id))
            .frame(width: width, height: width / Layout.coverAspect)
            .clipShape(.rect(cornerRadius: dimensions.radius.radius4, style: .continuous))
    }

    fileprivate func Caption(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(.tertiary)
    }
}
