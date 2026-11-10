//
//  RecommendationsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/10/2026.
//

import SwiftUI

struct RecommendationsScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var removing: RecommendationModelOption?
    @State private var confirmingCellular: RecommendationModelOption?

    private enum Layout {
        static let glyphWidth: CGFloat = 28
    }

    private var models: Compositor.Recommendations { compositor.recommendations }

    private var active: RecommendationModelOption? {
        RecommendationModelOption.all.first(where: models.isSelected)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                Status

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Models")

                    ForEach(RecommendationModelOption.all.reversed()) { option in
                        ModelRow(option)
                    }

                    Text("Models run on this device, and one is in use at a time.")
                        .font(.caption)
                        .foregroundStyle(.muted)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
            .animation(.settle, value: models.selectedPackId)
        }
        .navigationTitle("Recommendations")
        .navigationSubtitle("Suggestions based on what series are about")
        .task { await models.refresh() }
        .alert(
            "Remove \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { option in
            Button("Remove", role: .destructive) { models.remove(option) }
            Button("Cancel", role: .cancel) {}
        } message: { option in
            Text(
                models.isSelected(option)
                    ? "Removes this model and its prepared files. Similar titles are unavailable until another recommendation model is selected."
                    : "Removes this model and its prepared files."
            )
        }
        .alert(
            cellularTitle(confirmingCellular),
            isPresented: Binding(
                get: { confirmingCellular != nil }, set: { if !$0 { confirmingCellular = nil } }),
            presenting: confirmingCellular
        ) { option in
            Button("Download") { models.download(option) }
            Button("Wait for Wi-Fi", role: .cancel) {}
        } message: { option in
            Text("\(option.name) is stored on this device once downloaded.")
        }
    }

    private func cellularTitle(_ option: RecommendationModelOption?) -> String {
        guard let option, let bytes = models.state(option).available?.bytes else {
            return "Download over Mobile Data?"
        }
        return "Download \(bytes.formatted(.byteCount(style: .file))) over Mobile Data?"
    }

    private func requestDownload(_ option: RecommendationModelOption) {
        if compositor.connection.usesCellular {
            confirmingCellular = option
        } else {
            models.download(option)
        }
    }

    private var Status: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: "sparkles")
                .font(.title3)
                .foregroundStyle(active == nil ? Palette.muted : Palette.brand)
                .frame(width: Layout.glyphWidth)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(active.map { "\($0.name) Is On" } ?? "No Model In Use")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .contentTransition(.opacity)

                Text(
                    active.map { "Powers \($0.features.formatted(.list(type: .and)))" }
                        ?? "Similar titles are unavailable until a recommendation model is selected."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    private func Badge(_ title: String, tone: Palette.Tone) -> some View {
        Text(title)
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundStyle(tone.text)
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.vertical, dimensions.spacing.space2)
            .background(tone.subtle, in: .capsule)
    }

    @ViewBuilder
    private func ModelRow(_ option: RecommendationModelOption) -> some View {
        let state = models.state(option)
        let selected = models.isSelected(option)

        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    HStack(spacing: dimensions.spacing.space8) {
                        Text(option.name)
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        if selected {
                            Badge("In Use", tone: .success)
                        } else if option.isRecommended {
                            Badge("Recommended", tone: .brand)
                        }
                    }

                    Text(option.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                VStack(spacing: dimensions.spacing.space4) {
                    Action(option, state: state, selected: selected)
                        .disabled(models.isBusy && state.operation != .downloading)

                    if let size = downloadSize(state) {
                        Text(size)
                            .font(.caption2)
                            .foregroundStyle(.muted)
                            .monospacedDigit()
                    }
                }
            }

            if state.progress != nil {
                DownloadProgress(done: state.done, total: state.total)
            }

            if let failure = state.failure {
                Text(failure.sentence)
                    .font(.caption2)
                    .foregroundStyle(.danger)
                    .lineLimit(2)
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                ForEach(option.features, id: \.self) { feature in
                    HStack(spacing: dimensions.spacing.space8) {
                        Image(systemName: "checkmark")
                            .font(.caption2)
                            .foregroundStyle(.success)

                        Text(feature)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .animation(.settle, value: state.operation)
        .animation(.settle, value: state.installed)
        .animation(.settle, value: state.failure)
        .animation(.settle, value: selected)
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    private func downloadSize(_ state: Compositor.Recommendations.ModelState) -> String? {
        guard state.operation == nil, state.installed == nil || state.hasUpdate else { return nil }

        return state.available?.bytes.formatted(.byteCount(style: .file))
    }

    @ViewBuilder
    private func Action(
        _ option: RecommendationModelOption,
        state: Compositor.Recommendations.ModelState,
        selected: Bool
    ) -> some View {
        if state.operation == .downloading {
            Pill("Cancel") { models.cancel(option) }
                .accessibilityLabel("Cancel \(option.name) download")
        } else if let operation = state.operation {
            Label(operation.label, systemImage: "progress.indicator")
                .font(.caption)
                .foregroundStyle(.muted)
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: !reduceMotion)
        } else if state.installed == nil {
            Pill("Download") { requestDownload(option) }
        } else {
            HStack(spacing: dimensions.spacing.space12) {
                if state.hasUpdate {
                    Pill("Update") { requestDownload(option) }
                } else if !selected {
                    Pill("Use") { models.select(option) }
                }
                RemoveButton(option)
            }
        }
    }

    private func Pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(Palette.Tone.brand.text)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .background(Palette.Tone.brand.subtle, in: .capsule)
            .buttonStyle(.plain)
    }

    private func RemoveButton(_ option: RecommendationModelOption) -> some View {
        Button {
            removing = option
        } label: {
            Image(systemName: "trash")
                .font(.caption)
                .foregroundStyle(.danger)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(option.name)")
    }
}

struct DownloadProgress: View {
    let done: Int64
    let total: Int64

    @Environment(\.dimensions) private var dimensions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var from: Int64
    @State private var target: Int64
    @State private var arrived = Date.now
    @State private var glide: TimeInterval = 0

    private static let longestGlide: TimeInterval = 1

    init(done: Int64, total: Int64) {
        self.done = done
        self.total = total
        _from = State(initialValue: done)
        _target = State(initialValue: done)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { timeline in
            let shown = reduceMotion ? target : shown(at: timeline.date)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                ProgressView(value: Double(shown), total: Double(max(total, 1)))
                    .tint(.brand)

                Text(
                    "\(shown.formatted(.byteCount(style: .file))) of \(total.formatted(.byteCount(style: .file)))"
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
        .onChange(of: done) { _, newValue in
            let now = Date.now
            from = shown(at: now)
            target = newValue
            glide = min(now.timeIntervalSince(arrived), Self.longestGlide)
            arrived = now
        }
    }

    private func shown(at date: Date) -> Int64 {
        Self.interpolated(from: from, to: target, elapsed: date.timeIntervalSince(arrived), over: glide)
    }

    static func interpolated(from: Int64, to: Int64, elapsed: TimeInterval, over glide: TimeInterval)
        -> Int64
    {
        guard glide > 0 else { return to }

        let fraction = min(max(elapsed / glide, 0), 1)

        return from + Int64(Double(to - from) * fraction)
    }
}

extension RecommendationModelOption {
    fileprivate var isRecommended: Bool { contract == V4Pack.contract }

    fileprivate var features: [String] {
        isRecommended
            ? ["Similar Titles", "Rails grouped by theme", "Picked for You", "Search by Story"]
            : ["Similar Titles"]
    }
}
