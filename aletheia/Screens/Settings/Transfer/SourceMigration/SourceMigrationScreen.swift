//
//  SourceMigrationScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

extension EnvironmentValues {
    @Entry fileprivate var sourceMigrationStepPressed = false
}

private struct SourceMigrationStepButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .environment(\.sourceMigrationStepPressed, configuration.isPressed)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct SourceMigrationScreen: View {
    var onFinish: () -> Void

    @State private var selectedFromSourceSlug: String?
    @State private var mode: OriginMigrationMode = .migrate
    @State private var composer: MigrationComposer<SourceMigrationEntry>?
    @State private var showingQueue = false
    @State private var counts: [String: Int] = [:]

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.router) private var router
    @Environment(\.sourceMigrationStepPressed) private var pressed

    private enum Layout {
        static let iconSize: CGFloat = 32
        static let tint: Double = 0.3
        static let emptyOpacity: Double = 0.5
        static let overlineTracking: CGFloat = 1.2
    }

    private var availableSources: [Source] {
        compositor.registry.sources
    }

    var body: some View {
        FromStep
            .task { counts = await SourceSeriesCounts.load(from: compositor.database) }
            .onChange(of: selectedFromSourceSlug) { composer = nil }
    }

    // MARK: Step 1 - From

    private var FromStep: some View {
        FromStepContent
            .modifier(
                Chrome(
                    title: "Choose a Source",
                    subtitle: Text("Which source to move series off"),
                    onClose: onFinish
                ) {
                    if selectedFromSourceSlug != nil {
                        NavigationLink {
                            ModeStep
                        } label: {
                            Step(
                                overline: "Next", title: "How to Move", glyph: "arrow.right",
                                tone: .brand)
                        }
                        .buttonStyle(SourceMigrationStepButtonStyle())
                    }
                }
            )
    }

    // MARK: Step 2 - Mode

    private var ModeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                ForEach(OriginMigrationMode.allCases) { option in
                    ModeRow(option)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space48)
            .sensoryFeedback(.selection, trigger: mode)
        }
        .onChange(of: mode) { composer = nil }
        .modifier(
            Chrome(
                title: "How to Move",
                subtitle: Text(fromSourceName ?? ""),
                onClose: onFinish
            ) {
                NavigationLink {
                    ToStepLoader
                } label: {
                    Step(overline: "Next", title: "Sources", glyph: "arrow.right", tone: .brand)
                }
                .buttonStyle(SourceMigrationStepButtonStyle())
            }
        )
    }

    @ViewBuilder
    private var ToStepLoader: some View {
        if let composer {
            ToStep(composer)
        } else {
            ProgressView()
                .task { composer = makeComposer() }
        }
    }

    private var fromSourceName: String? {
        guard let selectedFromSourceSlug else { return nil }
        return availableSources
            .first { $0.descriptor.slug == selectedFromSourceSlug }?
            .descriptor.name
    }

    private func targets(_ composer: MigrationComposer<SourceMigrationEntry>) -> [Source] {
        composer.availableSources.filter { $0.descriptor.slug != selectedFromSourceSlug }
    }

    private func makeComposer() -> MigrationComposer<SourceMigrationEntry>? {
        guard let selectedFromSourceSlug else { return nil }
        return MigrationComposer(
            source: SeriesOnSourceMigrationSource(
                sourceSlug: selectedFromSourceSlug, database: compositor.database),
            searching: LiveMigrationSearcher(),
            committing: OriginMigrationCommitter(
                database: compositor.database,
                registry: compositor.registry,
                refresher: compositor.refresh,
                mode: mode
            ),
            registry: compositor.registry
        )
    }

    @ViewBuilder
    private var FromStepContent: some View {
        if availableSources.isEmpty {
            ContentUnavailableView {
                Label("No Sources Installed", systemImage: "square.stack.3d.up.slash")
            } description: {
                Text("Install a source before moving series between them.")
            } actions: {
                Button("Browse Sources") {
                    onFinish()
                    router.tab = .sources
                }
                .buttonStyle(.glassProminent)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    ForEach(availableSources, id: \.descriptor.slug) { source in
                        FromRow(source)
                    }
                    .sensoryFeedback(.selection, trigger: selectedFromSourceSlug)
                }
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.top, dimensions.spacing.space8)
                .padding(.bottom, dimensions.spacing.space48)
            }
        }
    }

    private func FromRow(_ source: Source) -> some View {
        let chosen = selectedFromSourceSlug == source.descriptor.slug
        let count = counts[source.descriptor.slug] ?? 0

        return HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(
                source.descriptor.icon, size: Layout.iconSize,
                cornerRadius: dimensions.radius.radius8)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(source.descriptor.name)
                    .font(.subheadline)

                if count == 0 {
                    Text("No series")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("^[\(count) series](inflect: true)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if chosen {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.brand)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(dimensions.spacing.space12)
        .background(
            chosen ? Palette.brand.opacity(Layout.tint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .opacity(count == 0 ? Layout.emptyOpacity : 1)
        .contentShape(.rect)
        .tappable { selectedFromSourceSlug = source.descriptor.slug }
        .disabled(count == 0)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: Step 3 - To

    private func ToStep(_ composer: MigrationComposer<SourceMigrationEntry>) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                ForEach(targets(composer), id: \.descriptor.slug) { source in
                    ToRow(composer, source)
                }

                Text("Every entry is searched across the sources selected here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let failure = composer.loadFailure {
                    Text(failure)
                        .font(.caption)
                        .foregroundStyle(.dangerText)
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space48)
        }
        .modifier(
            Chrome(
                title: "Sources",
                subtitle: Text(
                    "^[\(composer.selectedSourceSlugs.count) source](inflect: true) selected"),
                onClose: onFinish
            ) {
                StartButton(composer)
            }
        )
        .navigationDestination(isPresented: $showingQueue) {
            OriginMigrationScreen(composer: composer, mode: mode, onFinish: onFinish)
        }
    }

    private func ModeRow(_ option: OriginMigrationMode) -> some View {
        let chosen = mode == option

        return HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(option.label)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Text(option.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if chosen {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.brand)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(dimensions.spacing.space12)
        .background(
            chosen ? Palette.brand.opacity(Layout.tint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .contentShape(.rect)
        .tappable { mode = option }
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func ToRow(_ composer: MigrationComposer<SourceMigrationEntry>, _ source: Source)
        -> some View
    {
        let selected = composer.selectedSourceSlugs.contains(source.descriptor.slug)

        return HStack(spacing: dimensions.spacing.space12) {
            SourceIcon(
                source.descriptor.icon, size: Layout.iconSize,
                cornerRadius: dimensions.radius.radius8)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(source.descriptor.name)
                    .font(.subheadline)

                Text(source.descriptor.baseURL.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 0)

            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.brand)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(dimensions.spacing.space12)
        .background(
            selected ? Palette.brand.opacity(Layout.tint) : .clear,
            in: .rect(cornerRadius: dimensions.radius.radius16)
        )
        .background(Palette.surface, in: .rect(cornerRadius: dimensions.radius.radius16))
        .contentShape(.rect)
        .tappable { composer.toggleSource(source.descriptor.slug) }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func StartButton(_ composer: MigrationComposer<SourceMigrationEntry>) -> some View {
        let canStart = !composer.selectedSourceSlugs.isEmpty && !composer.loading

        return Button {
            Task {
                await composer.start()
                if !composer.rows.isEmpty { showingQueue = true }
            }
        } label: {
            Step(
                overline: composer.loading ? "Loading" : "Start",
                title: composer.loading ? "Series" : mode.progressLabel,
                glyph: "arrow.right",
                tone: .brand,
                loading: composer.loading
            )
        }
        .buttonStyle(SourceMigrationStepButtonStyle())
        .disabled(!canStart)
        .opacity(canStart || composer.loading ? 1 : 0.5)
    }

    // MARK: Chrome

    private func Step(
        overline: String,
        title: String,
        glyph: String,
        tone: Palette.Tone,
        loading: Bool = false
    ) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(overline.uppercased())
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .tracking(Layout.overlineTracking)
                    .foregroundStyle(.secondary)

                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .contentTransition(.opacity)
            }

            Spacer(minLength: 0)

            if loading {
                ProgressView()
            } else {
                Image(systemName: glyph)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .contentTransition(.symbolEffect(.replace))
                    .scaleEffect(x: pressed ? 1.15 : 1, y: 1, anchor: .leading)
                    .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressed)
            }
        }
        .foregroundStyle(tone.text)
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            tone.subtle,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
        .animation(.settle, value: loading)
    }

    private struct Chrome<Footer: View>: ViewModifier {
        let title: String
        let subtitle: Text
        var onClose: () -> Void
        @ViewBuilder var footer: () -> Footer

        @Environment(\.dimensions) private var dimensions

        func body(content: Content) -> some View {
            content
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) {
                    footer()
                        .padding(.horizontal, dimensions.screenMargin)
                        .padding(.bottom, dimensions.spacing.space8)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close", systemImage: "xmark", action: onClose)
                            .labelStyle(.iconOnly)
                    }
                }
        }
    }
}
