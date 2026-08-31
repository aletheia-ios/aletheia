//
//  TranslationScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI
import Translation

struct TranslationScreen: View {
    @Environment(\.dimensions) private var dimensions
    @Environment(\.scenePhase) private var scenePhase

    @State private var languages: [Locale.Language] = []
    @State private var statuses: [String: LanguageAvailability.Status] = [:]
    @State private var loading = true
    @Namespace private var glass

    private var installed: Int {
        statuses.values.count { $0 == .installed }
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
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if languages.isEmpty {
                ContentUnavailableView(
                    "Translation Unavailable",
                    systemImage: "translate",
                    description: Text("This device can't translate between languages.")
                )
            } else {
                Content
            }
        }
        .animation(.settle, value: statuses)
        .navigationTitle("Translation")
        .navigationSubtitle("Languages you can translate from while reading")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await load() }
        }
    }

    private var Content: some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space24) {
                Hero
                Required
                Languages
                Footnote
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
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
            return Text("Nothing downloaded yet - bubbles you draw over won't translate.")
        }

        guard !isReady else {
            return Text("Every language a series is published in is ready to translate.")
        }

        return Text("^[\(installed) language](inflect: true) ready, \(languages.count - installed) to go.")
    }

    private var Required: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Required")

            HStack(spacing: dimensions.spacing.space12) {
                Text(TranslationConfiguration.targetName)
                    .font(.subheadline)

                Spacer(minLength: 0)

                State(englishReady)
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )
        }
    }

    private var Languages: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Available")

            VStack(spacing: dimensions.spacing.space12) {
                ForEach(Array(languages.enumerated()), id: \.element.minimalIdentifier) {
                    index, language in
                    if index > 0 { Divider() }
                    Row(language)
                }
            }
            .padding(dimensions.spacing.space16)
            .glassEffect(
                .regular,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )
        }
    }

    private func Row(_ language: Locale.Language) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Text(name(of: language))
                .font(.subheadline)

            Spacer(minLength: 0)

            State(statuses[language.minimalIdentifier] == .installed)
        }
    }

    private func State(_ ready: Bool) -> some View {
        Text(ready ? "Ready" : "Not Downloaded")
            .font(.subheadline.weight(.semibold))
            .fontDesign(.rounded)
            .foregroundStyle(ready ? Palette.successText : Palette.muted)
    }

    @ViewBuilder
    private var Footnote: some View {
        if !isReady {
            VStack(spacing: dimensions.spacing.space12) {
                Banner(
                    title: Text("How to Download"),
                    message: Text(instructions),
                    systemImage: "info.circle",
                    tone: installed > 0 ? .neutral : .warning
                )

                Text("Reopen the app if a download doesn't show up here.")
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, dimensions.spacing.space8)
            }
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
        let availability = LanguageAvailability()
        let supported = await availability.supportedLanguages
            .filter { language in
                guard let code = language.languageCode else { return false }
                return TranslationConfiguration.sources.contains(code)
            }

        let pairs = await withTaskGroup(of: (String, LanguageAvailability.Status).self) { group in
            for language in supported {
                group.addTask {
                    let status = await availability.status(
                        from: language, to: TranslationConfiguration.target)
                    return (language.minimalIdentifier, status)
                }
            }

            var collected: [String: LanguageAvailability.Status] = [:]
            for await pair in group {
                collected[pair.0] = pair.1
            }
            return collected
        }

        statuses = pairs
        languages = supported.sorted { name(of: $0) < name(of: $1) }
        loading = false
    }
}

#Preview {
    NavigationStack {
        TranslationScreen()
    }
}
