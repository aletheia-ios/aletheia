//
//  SourceSettingsSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 22/8/2026.
//

import SwiftUI

struct SourceSettingsSheet: View {
    let vm: SourceSettingsViewModel
    let source: SourceRecord

    @Environment(\.database) private var database
    @Environment(\.compositor) private var compositor
    @Environment(\.dismiss) private var dismiss

    @State private var hideFromSearch: SearchVisibility
    @State private var requiresFaceId: Bool
    @State private var options: SourceSettingValues = [:]

    init(vm: SourceSettingsViewModel, source: SourceRecord) {
        self.vm = vm
        self.source = source
        _hideFromSearch = State(initialValue: source.hideFromSearch)
        _requiresFaceId = State(initialValue: source.requiresFaceId)
    }

    private var declared: [SourceSetting] {
        compositor.registry.source(slug: source.slug)?.descriptor.settings ?? []
    }

    private var missing: [SourceSetting] {
        declared.filter { $0.isRequired && (options[$0.id]?.isEmpty ?? true) }
    }

    var body: some View {
        NavigationStack {
            Form {
                if !declared.isEmpty {
                    Section {
                        ForEach(declared) { setting in
                            Field(setting)
                        }
                    } header: {
                        Text("Source Options")
                    } footer: {
                        if !missing.isEmpty {
                            Text("Required before this source can be used.")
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
                        "Automatic hides adult-only sources and shows the rest. Pick Hidden or Shown to choose for this source."
                    )
                }

                Section {
                    Toggle("Require Face ID", isOn: $requiresFaceId)
                } footer: {
                    Text(
                        "This source's own screen stays locked until unlocked with Face ID. Unlocking lasts for this app session only."
                    )
                }
            }
            .navigationTitle(source.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        Task { await saveOptions() }
                        dismiss()
                    }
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
            .task {
                let declared = declared
                guard !declared.isEmpty else { return }
                options = store.values(for: source.slug, declared: declared)
            }
        }
    }

    private var store: SourceSettingsStore {
        SourceSettingsStore(database: database, registry: compositor.registry)
    }

    private func saveOptions() async {
        let declared = declared
        guard !declared.isEmpty else { return }

        do {
            try await store.save(options, for: source.slug, declared: declared)
        } catch {
            AppLog.shared.log(
                "settings save failed for '\(source.slug)' - \(error)", level: .error,
                category: "sources")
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
            Picker(name, selection: text(setting.id)) {
                ForEach(choices) { choice in
                    Text(choice.name).tag(choice.id)
                }
            }
        }
    }

    private func text(_ id: String) -> Binding<String> {
        Binding(get: { options[id] ?? "" }, set: { options[id] = $0 })
    }

    private func flag(_ id: String) -> Binding<Bool> {
        Binding(get: { options[id] == "true" }, set: { options[id] = $0 ? "true" : "false" })
    }
}
