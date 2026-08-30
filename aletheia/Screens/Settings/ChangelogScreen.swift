//
//  ChangelogScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct ChangelogScreen: View {
    @Environment(\.database) private var database
    @Environment(\.dimensions) private var dimensions

    @State private var applied: DatabaseVersion?

    private enum Layout {
        static let kindWidth: CGFloat = 64
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                ForEach(Changelog.releases) { release in
                    Release(release)
                }

                Schema
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle("What's New")
        .navigationBarTitleDisplayMode(.inline)
        .task { applied = try? database.appliedSchema() }
    }

    private func Release(_ release: Changelog.Release) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            SectionHeader(title: release.version.number) {
                if release.version == current {
                    Badge(text: "Installed", tone: .success, size: .compact)
                }
            }

            Text(release.date.formatted(date: .abbreviated, time: .omitted))
                .font(.caption)
                .foregroundStyle(.muted)

            VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
                ForEach(release.notes) { note in
                    Entry(note)
                }
            }
            .padding(.top, dimensions.spacing.space4)
        }
    }

    private var current: DatabaseVersion? {
        DatabaseVersion(marketing: Constants.App.version)
    }

    @ViewBuilder
    private var Schema: some View {
        if let applied {
            Text("Database at \(applied.description)")
                .font(.caption)
                .foregroundStyle(.muted)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, dimensions.spacing.space8)
        }
    }

    private func Entry(_ note: Changelog.Note) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space8) {
            Text(note.kind.rawValue)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.muted)
                .frame(width: Layout.kindWidth, alignment: .leading)

            Text(note.text)
                .font(.subheadline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    NavigationStack {
        ChangelogScreen()
    }
}
