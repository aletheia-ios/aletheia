//
//  TranslationScreen.swift
//  Aletheia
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

    private enum Layout {
        static let glyphWidth: CGFloat = 28
        static let skeletonRows = 6
        static let skeletonWidth: CGFloat = 120
        static let skeletonBar: CGFloat = 14
        static let skeletonOpacity = 0.1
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
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                Engines
                Wand
                AppleLanguages
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
            .animation(.settle, value: statuses)
            .animation(.settle, value: loading)
        }
        .navigationTitle("Translations")
        .navigationSubtitle(subtitle)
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

    private var subtitle: Text {
        guard installed > 0 else {
            return Text("Translate pages while reading")
        }

        guard !isReady else {
            return Text("All languages ready")
        }

        return Text("\(installed) of ^[\(languages.count) language](inflect: true) ready")
    }

    private func Card(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(dimensions.spacing.space12)
            .frame(minHeight: dimensions.touchTarget)
            .background(
                Palette.surface,
                in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
            )
    }

    private func Status(_ title: String, tone: Palette.Tone) -> some View {
        Text(title)
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundStyle(tone.text)
            .padding(.horizontal, dimensions.spacing.space8)
            .padding(.vertical, dimensions.spacing.space2)
            .background(tone.subtle, in: .capsule)
            .contentTransition(.opacity)
    }
}

extension TranslationScreen {
    fileprivate var Engines: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Engines")

            ForEach(TranslationEngine.allCases) { engine in
                EngineRow(engine)
            }

            Text("Pick one from the reader when translating.")
                .font(.caption)
                .foregroundStyle(.muted)
        }
    }

    fileprivate func EngineRow(_ engine: TranslationEngine) -> some View {
        Card {
            HStack(spacing: dimensions.spacing.space12) {
                Glyph(engine)
                    .frame(width: Layout.glyphWidth, height: Layout.glyphWidth)

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(engine.label)
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    Text(engine.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if engine == .apple, !loading {
                    Status(
                        englishReady ? "Ready" : "No Languages",
                        tone: englishReady ? .success : .warning
                    )
                    .transition(.opacity)
                }
            }
        }
    }

    @ViewBuilder
    fileprivate func Glyph(_ engine: TranslationEngine) -> some View {
        if let icon = engine.icon {
            Image(ImageResource(name: icon, bundle: .main))
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: dimensions.radius.radius4, style: .continuous))
        } else {
            Image(systemName: engine.symbol)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}

extension TranslationScreen {
    fileprivate var Wand: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Wand")

            Card {
                VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                    HStack(spacing: dimensions.spacing.space12) {
                        Image(systemName: "wand.and.sparkles")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: Layout.glyphWidth)

                        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                            Text("Panel Detector")
                                .font(.subheadline)
                                .fontWeight(.semibold)

                            Text("Finds the panels on a page for you")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if let detail = detectorDetail {
                                Text(detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 0)

                        Detector
                    }

                    if let progress = detector.progress {
                        ProgressView(value: progress)
                            .tint(.brand)
                    }

                    if let message = detector.errorMessage {
                        Text(message)
                            .font(.caption2)
                            .foregroundStyle(.danger)
                            .lineLimit(2)
                    }
                }
                .animation(.settle, value: detector.operation)
                .animation(.settle, value: detector.isReady)
                .animation(.settle, value: detector.errorMessage)
            }
        }
    }

    fileprivate static var demoDetector: Bool {
        #if DEBUG
            DemoMode.holds("translation-detector")
        #else
            false
        #endif
    }

    @ViewBuilder
    fileprivate var Detector: some View {
        if detector.isBusy {
            Spinner()
        } else {
            HStack(spacing: dimensions.spacing.space12) {
                if detector.hasUpdate {
                    DetectorPill("Update")
                } else if detector.isReady {
                    Status("Ready", tone: .success)
                } else {
                    DetectorPill(detector.errorMessage == nil ? "Download" : "Try Again")
                }

                if detector.isDownloaded || Self.demoDetector {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(.danger)
                        .tappable { removingDetector = true }
                        .accessibilityLabel("Remove Panel Detector")
                }
            }
        }
    }

    fileprivate func DetectorPill(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(Palette.Tone.brand.text)
            .padding(.horizontal, dimensions.spacing.space12)
            .padding(.vertical, dimensions.spacing.space8)
            .background(Palette.Tone.brand.subtle, in: .capsule)
            .tappable { detector.download() }
    }

    fileprivate var detectorDetail: String? {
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
}

extension TranslationScreen {
    fileprivate var AppleLanguages: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Apple Languages")

            if loading {
                Skeleton
                    .transition(.opacity)
            } else {
                Footnote

                LanguageList
                    .transition(.opacity)

                Text("Only used by Apple. Google and DeepL don't need them.")
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
        }
    }

    fileprivate var LanguageList: some View {
        Card {
            VStack(spacing: dimensions.spacing.space12) {
                if languages.isEmpty {
                    Text("None are available on this device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: dimensions.spacing.space12) {
                        HStack(spacing: dimensions.spacing.space8) {
                            Text(TranslationConfiguration.targetName)
                                .font(.subheadline)
                                .fontWeight(.semibold)

                            Status("Required", tone: .brand)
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
        }
    }

    fileprivate func Row(_ language: Locale.Language) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(name(of: language))
                .font(.subheadline)

            Spacer(minLength: 0)

            State(statuses[language.minimalIdentifier] == true)
        }
    }

    fileprivate func State(_ ready: Bool) -> some View {
        Text(ready ? "Downloaded" : "Not Downloaded")
            .font(.caption)
            .foregroundStyle(ready ? Palette.successText : Palette.muted)
            .contentTransition(.opacity)
    }

    fileprivate var Skeleton: some View {
        Card {
            VStack(spacing: dimensions.spacing.space12) {
                ForEach(0..<Layout.skeletonRows, id: \.self) { index in
                    if index > 0 { Divider() }

                    HStack {
                        RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                            .fill(.primary.opacity(Layout.skeletonOpacity))
                            .frame(width: Layout.skeletonWidth, height: Layout.skeletonBar)

                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    fileprivate var Footnote: some View {
        if !isReady, !languages.isEmpty {
            Banner(
                title: Text("How to Download"),
                message: Text(instructions),
                systemImage: "info.circle",
                tone: installed > 0 ? .neutral : .warning
            )
            .transition(.opacity)
        }
    }

    fileprivate var instructions: AttributedString {
        var text = AttributedString("In the Settings app, open ")

        var path = AttributedString("Apps > Translate > Languages")
        path.font = .caption.weight(.bold)
        text.append(path)

        var closing = AttributedString(
            ", then download English along with the language you read. Reopen the app if a language doesn't show up here."
        )
        closing.font = .caption
        text.append(closing)

        return text
    }

    fileprivate func name(of language: Locale.Language) -> String {
        Locale.current.localizedString(forIdentifier: language.minimalIdentifier)
            ?? language.minimalIdentifier
    }
}

extension TranslationScreen {
    fileprivate func load() async {
        #if DEBUG
            do { try await DemoMode.park("settings-translations") } catch { return }
        #endif

        var sources = await TranslationAvailability.sources()

        #if DEBUG
            if DemoMode.faults("settings-translations-empty") { sources = [] }
        #endif

        statuses = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0.installed) })
        languages = sources.map(\.language)
        loading = false
    }
}
