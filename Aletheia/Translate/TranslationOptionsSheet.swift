//
//  TranslationOptionsSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct TranslationOptionsSheet: View {
    let translation: TranslationStore

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var engine = TranslationConfiguration.engine
    @State private var brush = TranslationConfiguration.brushLevel
    @State private var sensitivity = TranslationConfiguration.sensitivityLevel
    @State private var expected = TranslationConfiguration.expected
    @State private var languages: [TranslationAvailability.Language] = []

    private enum Layout {
        static let automatic = "Automatic"
        static let fillOpacity: Double = 0.06
        static let pillOpacity: Double = 0.08
        static let tintOpacity: Double = 0.3
        static let markerSize: CGFloat = 8
        static let progressWidth: CGFloat = 120
        static let glyphWidth: CGFloat = 28
        static let glyphHeight: CGFloat = 22
    }

    private var detector: Compositor.Detector { compositor.detector }

    private var sources: [Locale.Language] {
        engine == .apple ? installed(from: languages) : engine.sources
    }

    private func installed(from entries: [TranslationAvailability.Language]) -> [Locale.Language] {
        entries.filter(\.installed).map(\.language)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                    Languages

                    if engine == .apple {
                        Readiness
                    }

                    Brush

                    Wand
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.vertical, dimensions.spacing.space16)
            }
            .navigationTitle("Translation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.large])
        .environment(\.colorScheme, .dark)
        .animation(.settle, value: engine)
        .task { await load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await load() }
        }
    }

    private var Languages: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Languages")

            VStack(spacing: dimensions.spacing.space12) {
                Row("Expected") {
                    Picker("Expected", selection: $expected) {
                        Text(Layout.automatic).tag(Locale.Language?.none)

                        ForEach(sources, id: \.minimalIdentifier) { language in
                            Text(TranslationConfiguration.name(of: language))
                                .tag(Locale.Language?.some(language))
                        }
                    }
                    .labelsHidden()
                    .font(.subheadline)
                    .onChange(of: expected) { _, language in
                        TranslationConfiguration.expected = language
                    }
                }

                Divider()

                Row("Target") {
                    Text(TranslationConfiguration.targetName)
                        .font(.subheadline)
                        .foregroundStyle(.muted)
                }
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )

            Text("Picking the source language works better than guessing it per bubble.")
                .font(.caption)
                .foregroundStyle(.muted)
        }
    }

    private var Brush: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Brush")

            Card {
                SliderHeader(
                    "Brush Size",
                    "How thick a mark your finger leaves.",
                    value: "\(brush)"
                )

                Slider(
                    value: Binding(
                        get: { Double(brush) },
                        set: { brush = Int($0.rounded()) }
                    ),
                    in: Double(
                        TranslationConfiguration.Defaults.minimumBrushLevel)...Double(
                            TranslationConfiguration.Defaults.maximumBrushLevel),
                    step: 1
                ) {
                    Text("Brush Size")
                } minimumValueLabel: {
                    Bound("ant")
                } maximumValueLabel: {
                    Bound("lizard")
                }
                .tint(Palette.brand)
                .sensoryFeedback(.selection, trigger: brush)
                .onChange(of: brush) { _, level in
                    TranslationConfiguration.brushLevel = level
                }
            }

            Text("Marks already drawn keep the brush they were made with.")
                .font(.caption)
                .foregroundStyle(.muted)
        }
    }

    private var Wand: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Wand")

            Card {
                SliderHeader(
                    "Sensitivity",
                    "How easily a shape counts as a bubble.",
                    value: "\(sensitivity)"
                )

                Slider(
                    value: Binding(
                        get: { Double(sensitivity) },
                        set: { sensitivity = Int($0.rounded()) }
                    ),
                    in: Double(
                        TranslationConfiguration.Defaults.minimumSensitivityLevel)...Double(
                            TranslationConfiguration.Defaults.maximumSensitivityLevel),
                    step: 1
                ) {
                    Text("Sensitivity")
                } minimumValueLabel: {
                    Bound("minus.magnifyingglass")
                } maximumValueLabel: {
                    Bound("plus.magnifyingglass")
                }
                .tint(Palette.brand)
                .sensoryFeedback(.selection, trigger: sensitivity)
                .onChange(of: sensitivity) { _, level in
                    TranslationConfiguration.sensitivityLevel = level
                }
            }
            .disabled(!detector.isReady)
            .opacity(detector.isReady ? 1 : Layout.tintOpacity)

            if detector.isReady {
                Text("Higher finds more bubbles but can grab artwork too.")
                    .font(.caption)
                    .foregroundStyle(.muted)
            } else {
                Banner(
                    detectorBanner.title,
                    message: detectorBanner.message,
                    systemImage: "wand.and.sparkles"
                )
            }
        }
    }

    private var detectorBanner: (title: LocalizedStringKey, message: LocalizedStringKey) {
        switch detector.phase {
        case .downloading:
            ("Panel Detector downloading", "The wand is available once the download finishes")
        case .preparing:
            ("Panel Detector loading", "The wand is available once loading finishes")
        case .failed:
            ("Panel Detector unavailable", "Try again in Settings > Translations")
        case .missing, .ready:
            ("Panel Detector not installed", "Get it in Settings > Translations to use the wand")
        }
    }

    @ViewBuilder
    private var Readiness: some View {
        if !languages.isEmpty {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader("Apple Languages")

                VStack(spacing: dimensions.spacing.space12) {
                    ForEach(Array(languages.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { Divider() }

                        Row(entry.name) {
                            Text(entry.installed ? "Ready" : "Not downloaded")
                                .font(.subheadline.weight(.semibold))
                                .fontDesign(.rounded)
                                .foregroundStyle(
                                    entry.installed ? Palette.successText : Palette.muted)
                        }
                    }
                }
                .padding(dimensions.spacing.space16)
                .glassEffect(
                    .regular,
                    in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
                )

                Text("Add languages in the Settings app, under Apps > Translate > Languages.")
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
        }
    }

    private func load() async {
        languages = await TranslationAvailability.sources()

        reconcile(for: engine)
    }

    private func reconcile(for choice: TranslationEngine) {
        let sources = choice == .apple ? installed(from: languages) : choice.sources

        guard let expected, !sources.contains(expected) else { return }

        self.expected = nil
        TranslationConfiguration.expected = nil
    }

    private func Row(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(title)
                .font(.subheadline)

            Spacer(minLength: 0)

            trailing()
        }
    }

    private func Card(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            content()
        }
        .padding(dimensions.spacing.space16)
        .background {
            RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                .fill(.primary.opacity(Layout.fillOpacity))
        }
    }

    private func Bound(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func SliderHeader(_ title: String, _ summary: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(value)
                .font(.footnote.monospacedDigit())
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space2)
                .background(.primary.opacity(Layout.pillOpacity), in: .capsule)
        }
    }
}
