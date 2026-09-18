//
//  RecommendationsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 21/8/2026.
//

import SwiftUI

struct RecommendationsScreen: View {
    @State private var vm = RecommendationsViewModel()
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var showingAnalytics = false
    @State private var removing: RecommendationModelOption?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Models")

                    ForEach(RecommendationModelOption.all) { option in
                        ModelRow(option)
                    }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Diagnostics")

                    SettingsCard(
                        title: "Analytics",
                        systemImage: "sparkle.magnifyingglass",
                        detail: "What the model showed, and what came of it"
                    ) { showingAnalytics = true }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .navigationTitle("Recommendations")
        .navigationSubtitle("Series content data-based suggestions")
        .navigationDestination(isPresented: $showingAnalytics) { ImpressionsScreen() }
        .task { await vm.observe(service: compositor.recommendationsService) }
        .alert(
            "Remove \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { option in
            Button("Remove", role: .destructive) { vm.remove(option) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(
                "Deletes this model and its files. If it's the selected one, pick another model for Similar Titles."
            )
        }
    }

    @ViewBuilder
    private func ModelRow(_ option: RecommendationModelOption) -> some View {
        let state = vm.states[option.packId] ?? .init()

        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    HStack(spacing: dimensions.spacing.space8) {
                        Text(option.name)
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        if vm.isSelected(option) {
                            Text("Selected")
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
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Action(option, state: state)
                    .disabled(vm.isBusy)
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
        .animation(.settle, value: state.progress)
        .animation(.settle, value: state.status)
        .animation(.settle, value: state.operation)
        .animation(.settle, value: state.failure)
        .animation(.settle, value: vm.selectedPackId)
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .glassEffect(
            .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    @ViewBuilder
    private func Action(_ option: RecommendationModelOption, state: RecommendationsViewModel.ModelState)
        -> some View
    {
        if let operation = state.operation {
            ProgressView(operation.label)
                .font(.caption)
                .controlSize(.small)
        } else if vm.isDownloading(option), !vm.isDownloaded(option) {
            ProgressView()
                .controlSize(.small)
        } else if vm.isSelected(option) {
            Button {
                removing = option
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.danger)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(option.name)")
        } else if vm.isDownloaded(option) {
            HStack(spacing: dimensions.spacing.space12) {
                Button("Use") {
                    vm.select(option)
                }
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(Palette.Tone.brand.text)
                .padding(.horizontal, dimensions.spacing.space12)
                .padding(.vertical, dimensions.spacing.space8)
                .background(Palette.Tone.brand.subtle, in: .capsule)
                .buttonStyle(.plain)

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
        } else {
            Button("Download") {
                vm.download(option)
            }
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(Palette.Tone.brand.text)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .background(Palette.Tone.brand.subtle, in: .capsule)
            .buttonStyle(.plain)
        }
    }
}
