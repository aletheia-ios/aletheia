//
//  CollectionFailuresScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import GRDB
import SwiftUI

struct CollectionFailuresScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions

    @State private var vm: CollectionSettingsViewModel?
    @State private var failures: [CollectionRules.Failure] = []
    @State private var loading = true
    @State private var route: CollectionRecord.ID?

    var body: some View {
        List {
            if loading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else if failures.isEmpty {
                ContentUnavailableView {
                    Label("Nothing to Fix", systemImage: "checkmark.circle")
                } description: {
                    Text("Every collection's filters are working.")
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(failures) { failure in
                        Row(failure)
                    }
                } footer: {
                    Text(
                        "These collections have stopped updating. They keep what they already hold until their filters are fixed."
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Filters Needing Attention")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $route) { id in
            if let vm, let collection = vm.collections.first(where: { $0.id == id }) {
                CollectionSettingsScreen(vm: vm, collection: collection)
            }
        }
        .task { await load() }
    }

    private func Row(_ failure: CollectionRules.Failure) -> some View {
        Button {
            route = failure.id
        } label: {
            HStack(spacing: dimensions.spacing.space12) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(failure.name)
                        .foregroundStyle(.textPrimary)
                        .lineLimit(1)

                    Text(missing(failure))
                        .font(.caption)
                        .foregroundStyle(Palette.Tone.warning.text)
                        .lineLimit(2)
                }

                Spacer(minLength: dimensions.spacing.space8)

                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func missing(_ failure: CollectionRules.Failure) -> String {
        if failure.unsupported {
            return "Uses filters from a newer version of the app"
        }

        let names = failure.missing.map(\.name).sorted()

        guard names.count > 1 else {
            return "\(names.first ?? "Something") is no longer in your library"
        }

        return "\(names.joined(separator: ", ")) are no longer in your library"
    }

    private func load() async {
        let model =
            vm
            ?? CollectionSettingsViewModel(
                database: database, assets: compositor.assets, rules: compositor.rules)
        vm = model
        await model.load()

        failures =
            (try? await database.reader.read { db in
                try CollectionRules.failing(in: db)
            }) ?? []

        compositor.rules.replace(Set(failures.map(\.id)))

        loading = false
    }
}
