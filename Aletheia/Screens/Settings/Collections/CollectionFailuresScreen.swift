//
//  CollectionFailuresScreen.swift
//  Aletheia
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
    @State private var names: [String: String] = [:]
    @State private var loading = true
    @State private var route: CollectionRecord.ID?
    @State private var pushes = 0

    var body: some View {
        List {
            if loading {
                Spinner()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else if failures.isEmpty {
                UnavailableView("Nothing to Fix", systemImage: "checkmark.circle") {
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
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(item: $route) { id in
            if let vm, let collection = vm.collections.first(where: { $0.id == id }) {
                CollectionSettingsScreen(vm: vm, collection: collection)
            }
        }
        .task { await load() }
    }

    private func Row(_ failure: CollectionRules.Failure) -> some View {
        Button {
            pushes += 1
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

        let sources = failure.missing.filter { $0.reference == .source }

        return [
            phrase(
                failure.missing.subtracting(sources).map(\.name),
                one: "is no longer in your library", many: "are no longer in your library"),
            phrase(
                sources.map { names[$0.name] ?? $0.name },
                one: "is no longer installed", many: "are no longer installed"),
        ]
        .compactMap { $0 }
        .joined(separator: "; ")
    }

    private func phrase(_ names: [String], one: String, many: String) -> String? {
        let sorted = names.sorted()
        guard let first = sorted.first else { return nil }
        return sorted.count == 1
            ? "\(first) \(one)" : "\(sorted.formatted(.list(type: .and))) \(many)"
    }

    private func load() async {
        #if DEBUG
            do { try await DemoMode.park("settings-collection-failures") } catch { return }
        #endif

        let model =
            vm
            ?? CollectionSettingsViewModel(
                database: database, assets: compositor.assets, rules: compositor.rules,
                lists: compositor.lists)
        vm = model
        await model.load()

        failures =
            (try? await database.reader.read { db in
                try CollectionRules.failing(in: db)
            }) ?? []
        names = await model.sourceNames(for: Set(failures.flatMap(\.missing)))

        compositor.rules.replace(Set(failures.map(\.id)))

        loading = false
    }
}
