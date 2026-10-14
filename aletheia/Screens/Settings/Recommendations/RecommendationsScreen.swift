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

    private var models: Compositor.Recommendations { compositor.recommendations }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader("Models")

                ForEach(RecommendationModelOption.all) { option in
                    ModelRow(option)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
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
                            Text("In Use")
                                .font(.caption2)
                                .fontWeight(.medium)
                                .foregroundStyle(Palette.Tone.success.text)
                                .padding(.horizontal, dimensions.spacing.space8)
                                .padding(.vertical, dimensions.spacing.space2)
                                .background(Palette.Tone.success.subtle, in: .capsule)
                        }
                    }

                    Text(option.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)

                    if let detail = detailLine(state) {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)

                Action(option, state: state, selected: selected)
                    .disabled(models.isBusy)
            }

            if let progress = state.progress {
                ProgressView(value: progress)
                    .tint(.brand)
            }

            if let failure = state.failure {
                Text(failure.sentence)
                    .font(.caption2)
                    .foregroundStyle(.danger)
                    .lineLimit(2)
            }
        }
        .animation(.settle, value: state)
        .animation(.settle, value: selected)
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    private func detailLine(_ state: Compositor.Recommendations.ModelState) -> String? {
        if state.operation == .downloading, state.total > 0 {
            let done = state.done.formatted(.byteCount(style: .file))
            let total = state.total.formatted(.byteCount(style: .file))
            return "\(done) of \(total)"
        }
        if state.hasUpdate, let available = state.available {
            return "Update available: \(available.bytes.formatted(.byteCount(style: .file)))"
        }
        if state.installed == nil, let available = state.available {
            return available.bytes.formatted(.byteCount(style: .file))
        }
        return nil
    }

    @ViewBuilder
    private func Action(
        _ option: RecommendationModelOption,
        state: Compositor.Recommendations.ModelState,
        selected: Bool
    ) -> some View {
        if let operation = state.operation {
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
