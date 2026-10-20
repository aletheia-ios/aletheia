//
//  TranslationScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI
import Translation

struct TranslationScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.scenePhase) private var scenePhase

    @State private var languages: [Locale.Language] = []
    @State private var statuses: [String: Bool] = [:]
    @State private var loading = true
    @State private var removingDetector = false
    @Namespace private var glass

    private enum Layout {
        static let progressWidth: CGFloat = 120
        static let glyphSize: CGFloat = 22
    }

    private var detector: Compositor.Detector { compositor.detector }

    private var installed: Int {
        statuses.values.count { $0 }
    }

    private var isReady: Bool {
        !languages.isEmpty && installed == languages.count
    }

    private var englishReady: Bool {
        installed > 0
    }

    var body: some View {
        Group {
            if loading {
                Spinner()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Content
            }
        }
        .animation(.settle, value: statuses)
        .navigationTitle("Translations")
        .navigationSubtitle("Translate speech bubbles while reading")
        .task { await load() }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await detector.refresh()
        }
        .alert("Remove Panel Detector?", isPresented: $removingDetector) {
            Button("Remove", role: .destructive) { detector.remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "Removes the download and prepared model. The wand and Find Text stop finding panels until you get it again, though you can still draw around them by hand."
            )
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await load() }
        }
    }

    private var Content: some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space24) {
                if !languages.isEmpty {
                    Hero
                }
                Engines
                Wand
                AppleLanguages
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
        }
    }

    private var Hero: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space16) {
            HStack(spacing: dimensions.spacing.space16) {
                BackupPhaseIcon(
                    systemImage: isReady ? "checkmark.circle.fill" : "translate",
                    tint: isReady ? .success : .brand,
                    tintOpacity: isReady ? 0.18 : 0.15,
                    isSpinning: false,
                    bounceTrigger: isReady,
                    namespace: glass
                )

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(isReady ? "All Set" : "Languages")
                        .font(.headline)

                    summary
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )
        }
    }

    private var summary: Text {
        guard installed > 0 else {
            return Text("Nothing downloaded yet, so Apple can't translate bubbles you draw over.")
        }

        guard !isReady else {
            return Text("Every language a series is published in is ready to translate.")
        }

        return Text("^[\(installed) language](inflect: true) ready, \(languages.count - installed) to go.")
    }

    private var Engines: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Engines")

            VStack(spacing: dimensions.spacing.space12) {
                ForEach(Array(TranslationEngine.allCases.enumerated()), id: \.element.id) {
                    index, engine in
                    if index > 0 { Divider() }
                    EngineRow(engine)
                }
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )

            Text("Pick one from the reader when translating.")
                .font(.caption)
                .foregroundStyle(.muted)
        }
    }

    private func EngineRow(_ engine: TranslationEngine) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Glyph(engine)
                .frame(width: Layout.glyphSize, height: Layout.glyphSize)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(engine.label)
                    .font(.subheadline)

                Text(engine.detail)
                    .font(.caption)
                    .foregroundStyle(.muted)
            }

            Spacer(minLength: 0)

            State(engine == .apple ? englishReady : true)
        }
    }

    @ViewBuilder
    private func Glyph(_ engine: TranslationEngine) -> some View {
        if let icon = engine.icon {
            Image(ImageResource(name: icon, bundle: .main))
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: engine.symbol)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var AppleLanguages: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Apple Languages")

            VStack(spacing: dimensions.spacing.space12) {
                if languages.isEmpty {
                    Text("None are available on this device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: dimensions.spacing.space12) {
                        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                            Text(TranslationConfiguration.targetName)
                                .font(.subheadline)

                            Text("Required: it's half of every pair")
                                .font(.caption)
                                .foregroundStyle(.muted)
                        }

                        Spacer(minLength: 0)

                        State(englishReady)
                    }

                    ForEach(languages, id: \.minimalIdentifier) { language in
                        Divider()
                        Row(language)
                    }
                }
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )

            Footnote

            Text("Only used by Apple. Google and DeepL don't need them.")
                .font(.caption)
                .foregroundStyle(.muted)

            if !isReady, !languages.isEmpty {
                Text("Reopen the app if a language doesn't show up here.")
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
        }
    }

    private var Wand: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Wand")

            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text("Panel Detector")
                        .font(.subheadline)

                    Text("Finds speech bubbles on the page")
                        .font(.caption)
                        .foregroundStyle(.muted)

                    if let detail = detectorDetail {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(.muted)
                    }
                }

                Spacer(minLength: 0)

                Detector
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )
        }
    }

    @ViewBuilder
    private var Detector: some View {
        if let progress = detector.progress {
            ProgressView(value: progress)
                .frame(width: Layout.progressWidth)
        } else if detector.isBusy {
            Spinner()
        } else {
            VStack(alignment: .trailing, spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space12) {
                    if detector.hasUpdate {
                        DetectorPill("Update")
                    } else if detector.isReady {
                        State(true)
                    } else {
                        DetectorPill(detector.errorMessage == nil ? "Get" : "Try Again")
                    }
                    if detector.isDownloaded {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(.danger)
                            .tappable { removingDetector = true }
                            .accessibilityLabel("Remove Panel Detector")
                    }
                }
                if let message = detector.errorMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Palette.dangerText)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private func DetectorPill(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.brandText)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .background(Palette.Tone.brand.subtle, in: .capsule)
            .tappable { detector.download() }
    }

    private var detectorDetail: String? {
        if detector.operation == .downloading, detector.total > 0 {
            let done = detector.done.formatted(.byteCount(style: .file))
            let total = detector.total.formatted(.byteCount(style: .file))
            return "\(done) of \(total)"
        }
        guard !detector.isBusy, let available = detector.available else { return nil }
        let size = available.bytes.formatted(.byteCount(style: .file))
        if detector.hasUpdate { return "Update available: \(size)" }
        return detector.isDownloaded ? nil : size
    }

    private func Row(_ language: Locale.Language) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(name(of: language))
                .font(.subheadline)

            Spacer(minLength: 0)

            State(statuses[language.minimalIdentifier] == true)
        }
    }

    private func State(_ ready: Bool) -> some View {
        Image(systemName: ready ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(ready ? .success : .muted)
    }

    @ViewBuilder
    private var Footnote: some View {
        if !isReady, !languages.isEmpty {
            Banner(
                title: Text("How to Download"),
                message: Text(instructions),
                systemImage: "info.circle",
                tone: installed > 0 ? .neutral : .warning
            )
        }
    }

    private var instructions: AttributedString {
        var text = AttributedString("In the Settings app, open ")

        var path = AttributedString("Apps > Translate > Languages")
        path.font = .caption.weight(.bold)
        text.append(path)

        var closing = AttributedString(", then download English along with the language you read.")
        closing.font = .caption
        text.append(closing)

        return text
    }

    private func name(of language: Locale.Language) -> String {
        Locale.current.localizedString(forIdentifier: language.minimalIdentifier)
            ?? language.minimalIdentifier
    }

    private func load() async {
        let sources = await TranslationAvailability.sources()

        statuses = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0.installed) })
        languages = sources.map(\.language)
        loading = false
    }
}
