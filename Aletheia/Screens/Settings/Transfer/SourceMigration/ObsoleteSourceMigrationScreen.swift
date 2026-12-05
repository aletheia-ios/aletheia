//
//  ObsoleteSourceMigrationScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 6/9/2026.
//

import GRDB
import SwiftUI

struct ObsoleteSourceMigrationScreen: View {
    var onFinish: () -> Void

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var sources: [SourceRecord] = []
    @State private var successors: [String: String] = [:]
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                Spinner()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                UnavailableView(
                    sources.isEmpty ? LocalizedStringKey("No Replaced Sources") : "Coming Soon",
                    systemImage: "arrow.left.arrow.right.circle"
                ) {
                    Text(description)
                }
            }
        }
        .navigationTitle("Replaced Sources")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close", systemImage: "xmark", action: onFinish)
                    .labelStyle(.iconOnly)
            }
        }
        .task { await load() }
    }

    private var description: String {
        guard let slug = sources.first?.slug, let successor = successors[slug] else {
            return "No source on your device has been replaced, so there's nothing to move."
        }

        return sources.count == 1
            ? "\(sources[0].name) still holds series that could move to \(successor). Moving them from here is coming soon."
            : "\(sources.count) sources still hold series that could move to their replacements. Moving them from here is coming soon."
    }

    private func load() async {
        defer { isLoading = false }

        #if DEBUG
            do { try await DemoMode.park("settings-replaced") } catch { return }
        #endif

        let found = try? await compositor.database.reader.read { db in
            let successors = try SourceClaimRecord.successors(in: db)
            let rows =
                try SourceRecord
                .filter(Set(successors.keys).contains(SourceRecord.Columns.slug))
                .order(SourceRecord.Columns.name)
                .fetchAll(db)
            return (rows, successors)
        }

        sources = found?.0 ?? []
        successors = found?.1 ?? [:]
    }
}
