//
//  SourceSettingsSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import SwiftUI

struct SourceSettingsSheet: View {
    let vm: SourceSettingsViewModel
    let source: SourceRecord

    @Environment(\.database) private var database
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var hideFromSearch: SearchVisibility
    @State private var requiresFaceId: Bool
    @State private var activity: Visibility
    @State private var insights: Visibility
    @State private var recommendations: Visibility
    @State private var options: SourceSettingValues = [:]
    @State private var saved: SourceSettingValues = [:]
    @State private var confirmingRemoval = false

    private enum Layout {
        static let unsupportedOpacity: Double = 0.5
    }

    private var descriptor: SourceDescriptor? {
        compositor.registry.source(slug: source.slug)?.descriptor
    }

    private var capabilities: [SourceCapability] {
        guard let service = compositor.registry.source(slug: source.slug) else { return [] }
        return SourceCapability.listed.filter { service.capabilities.contains($0) }
    }

    init(vm: SourceSettingsViewModel, source: SourceRecord) {
        self.vm = vm
        self.source = source
        _hideFromSearch = State(initialValue: source.hideFromSearch)
        _requiresFaceId = State(initialValue: source.requiresFaceId)
        _activity = State(initialValue: source.activityVisibility)
        _insights = State(initialValue: source.insightsVisibility)
        _recommendations = State(initialValue: source.hideFromRecommendations)
    }

    private var live: SourceRecord {
        var live = source
        live.requiresFaceId = requiresFaceId
        return live
    }

    private var declared: [SourceSetting] {
        compositor.registry.source(slug: source.slug)?.descriptor.settings ?? []
    }

    private var missing: [SourceSetting] {
        SourceSettingsStore.missing(declared, in: options)
    }

    var body: some View {
        NavigationStack {
            Form {
                About

                Capabilities

                if !declared.isEmpty {
                    Section {
                        ForEach(declared) { setting in
                            Field(setting)
                        }
                    } header: {
                        Text("Source Options")
                    } footer: {
                        if !missing.isEmpty {
                            Text("Fill these in before you use this source.")
                        }
                    }
                }

                Section {
                    Picker("In Search", selection: $hideFromSearch) {
                        Text("Automatic").tag(SearchVisibility.unset)
                        Text("Hidden").tag(SearchVisibility.hidden)
                        Text("Shown").tag(SearchVisibility.shown)
                    }
                } footer: {
                    Text(
                        "Automatic keeps adult-only sources out of search and includes the rest. Hidden and Shown override that for this source."
                    )
                }

                Section {
                    VisibilityPicker(
                        title: "Activity", selection: $activity, fallback: live.activityDefault)

                    VisibilityPicker(
                        title: "Insights", selection: $insights, fallback: live.insightsDefault,
                        options: [.shown, .blurred])

                    VisibilityPicker(
                        title: "Recommendations", selection: $recommendations,
                        fallback: live.recommendationsDefault, options: [.shown, .hidden],
                        label: { $0 == .hidden ? "Exclude" : "Include" })
                } header: {
                    Text("Visibility")
                }

                Section {
                    Toggle("Require Face ID", isOn: $requiresFaceId)
                } footer: {
                    Text(
                        "Face ID is asked for when you browse this source. Series already in your library open as usual. It stays unlocked until you quit the app."
                    )
                }

                Removal
            }
            .scrollIndicators(.hidden)
            .onSubmit { saveOptions() }
            .navigationTitle(source.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
            .onChange(of: hideFromSearch) { _, value in
                guard let id = source.id else { return }
                Task { await vm.setHideFromSearch(value, for: id) }
            }
            .onChange(of: requiresFaceId) { _, value in
                guard let id = source.id else { return }
                Task { await vm.setRequiresFaceId(value, for: id) }
            }
            .onChange(of: activity) { _, value in
                guard let id = source.id else { return }
                Task { await vm.set(value, at: SourceRecord.Columns.activityVisibility, for: id) }
            }
            .onChange(of: insights) { _, value in
                guard let id = source.id else { return }
                Task { await vm.set(value, at: SourceRecord.Columns.insightsVisibility, for: id) }
            }
            .onChange(of: recommendations) { _, value in
                guard let id = source.id else { return }
                Task {
                    await vm.set(value, at: SourceRecord.Columns.hideFromRecommendations, for: id)
                }
            }
            .alert("Remove \(source.name)?", isPresented: $confirmingRemoval) {
                Button("Remove", role: .destructive) {
                    Task {
                        await vm.remove(source)
                        if vm.failure == nil { dismiss() }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "\(source.name) is deleted for good. Your series keep their chapters and reading progress, and show as disconnected until you reconnect them from Settings > Backup & Transfer."
                )
            }
            .alert(vm.failure?.title ?? "", isPresented: failing, presenting: vm.failure) { _ in
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.sentence)
            }
            .task {
                let declared = declared
                guard !declared.isEmpty else { return }
                options = store.values(for: source.slug, declared: declared)
                saved = options
            }
        }
        .onDisappear { saveOptions() }
    }

    private var failing: Binding<Bool> {
        Binding(get: { vm.failure != nil }, set: { if !$0 { vm.failure = nil } })
    }

    @ViewBuilder
    private var About: some View {
        Section {
            HStack(alignment: .top, spacing: dimensions.spacing.space12) {
                SourceIcon(
                    descriptor?.icon, size: dimensions.size.icon40,
                    cornerRadius: dimensions.radius.radius8)

                if let description = descriptor?.description, !description.isEmpty {
                    Text(description)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            LabeledContent("Website") {
                Link(
                    source.baseURL.host() ?? source.baseURL.absoluteString,
                    destination: source.baseURL)
            }

            if !source.displayedVersion.isEmpty {
                LabeledContent("Version", value: source.displayedVersion)
            }

            #if DEBUG
                if !source.displayedHash.isEmpty {
                    LabeledContent("Package") {
                        Text(source.displayedHash.prefix(12))
                            .monospaced()
                    }
                }

                if !source.contractVersion.isEmpty {
                    LabeledContent("Contract", value: source.contractVersion)
                }
            #endif

            if let languages = descriptor?.languages, !languages.isEmpty {
                LabeledContent(
                    "Languages", value: languages.map(\.displayName).joined(separator: ", "))
            }

            LabeledContent("Content", value: source.adult ? "Adult only" : "Not adult only")

            if let list = source.displayedListHost {
                LabeledContent("Source List", value: list)
            }

            if let installed = source.installedDate {
                LabeledContent(
                    "Installed", value: installed.formatted(.relative(presentation: .named)))
            }
        } header: {
            Text("About")
        }
    }

    private var Capabilities: some View {
        let supported = capabilities

        return Section {
            ForEach(SourceCapability.listed, id: \.self) { capability in
                let has = supported.contains(capability)

                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Label(capability.title, systemImage: capability.glyph)

                    Text(capability.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(has ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .opacity(has ? 1 : Layout.unsupportedOpacity)
                .accessibilityElement(children: .combine)
                .accessibilityHint(has ? "" : "Not supported by this source")
            }
        } header: {
            Text("Capabilities")
        }
    }

    @ViewBuilder
    private var Removal: some View {
        if vm.canRemove {
            Section {
                Button(role: .destructive) {
                    confirmingRemoval = true
                } label: {
                    Label("Remove Source", systemImage: "trash")
                        .foregroundStyle(.danger)
                }
                .disabled(vm.isRemoving)
            } footer: {
                Text("Your series keep their chapters and reading progress.")
            }
        }
    }

    private var store: SourceSettingsStore {
        SourceSettingsStore(database: database, registry: compositor.registry)
    }

    private func saveOptions() {
        let declared = declared
        guard !declared.isEmpty, options != saved else { return }

        let values = options
        let store = store
        saved = values

        Task {
            do {
                try await store.save(values, for: source.slug, declared: declared)
            } catch {
                AppLog.shared.log(
                    "settings save failed for '\(source.slug)' - \(error)", level: .error,
                    category: .sources)
                vm.failure = Failure(presenting: error, fallback: "Couldn't Save Source Settings")
            }
        }
    }

    @ViewBuilder
    private func Field(_ setting: SourceSetting) -> some View {
        switch setting {
        case .text(_, let name, let placeholder, _):
            TextField(name, text: text(setting.id), prompt: placeholder.map(Text.init))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

        case .secret(_, let name, _):
            SecureField(name, text: text(setting.id))

        case .toggle(_, let name, _):
            Toggle(name, isOn: flag(setting.id))

        case .select(_, let name, let choices, _):
            Picker(name, selection: choice(setting.id)) {
                ForEach(choices) { choice in
                    Text(choice.name).tag(choice.id)
                }
            }
        }
    }

    private func text(_ id: String) -> Binding<String> {
        Binding(get: { options[id] ?? "" }, set: { options[id] = $0 })
    }

    private func choice(_ id: String) -> Binding<String> {
        Binding(
            get: { options[id] ?? "" },
            set: {
                options[id] = $0
                saveOptions()
            })
    }

    private func flag(_ id: String) -> Binding<Bool> {
        Binding(
            get: { options[id] == "true" },
            set: {
                options[id] = $0 ? "true" : "false"
                saveOptions()
            })
    }
}
