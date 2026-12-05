//
//  OriginDetail.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct OriginDetail: View {
    let origin: DetailsSources.Origin

    @Environment(\.dimensions) private var dimensions
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var copied = 0

    private enum Layout {
        static let iconSize: CGFloat = 56
        static let placeholderOpacity: Double = 0.06
        static let codeFill: Double = 0.08
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                    Identity

                    if origin.quotable {
                        Code
                    }

                    Facts
                    Links
                }
                .padding(.horizontal, dimensions.spacing.space20)
                .padding(.vertical, dimensions.spacing.space16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(origin.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .sensoryFeedback(.success, trigger: copied)
    }

    private var Identity: some View {
        HStack(spacing: dimensions.spacing.space12) {
            Icon

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(origin.name)
                    .font(.headline)

                Text(origin.marker.map { "\($0) · \(origin.host)" } ?? origin.host)
                    .font(.caption)
                    .foregroundStyle(.muted)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var Icon: some View {
        SourceIcon(
            origin.icon, size: Layout.iconSize,
            cornerRadius: dimensions.radius.radius12)
    }

    private var Code: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text("Gallery Code")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.muted)

            HStack(spacing: dimensions.spacing.space12) {
                Text(origin.slug)
                    .font(.title3)
                    .monospaced()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Spacer(minLength: 0)

                Image(systemName: "doc.on.doc")
                    .font(.footnote)
                    .foregroundStyle(.muted)
            }
            .padding(.horizontal, dimensions.spacing.space16)
            .padding(.vertical, dimensions.spacing.space12)
            .background(
                .primary.opacity(Layout.codeFill),
                in: .rect(cornerRadius: dimensions.radius.radius12)
            )
            .tappable {
                UIPasteboard.general.string = origin.slug
                copied += 1
            }

            Text(
                "How this series is referred to on \(origin.name). Paste it into search to open it again."
            )
            .font(.caption)
            .foregroundStyle(.muted)
        }
    }

    private var Facts: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Fact("Chapters", value: Text("^[\(origin.chapterCount) chapter](inflect: true)"))

            if let fetchedDate = origin.fetchedDate {
                Fact("Last Fetched", value: LiveRelativeText(date: fetchedDate))
            }

            if let identity = origin.identity, !identity.isEmpty,
                let fingerprint = origin.fingerprint
            {
                Fact(
                    "Identity",
                    value: Text(identity)
                        .monospaced()
                        .lineLimit(1)
                        .truncationMode(.middle)
                )
                .contentShape(.rect)
                .tappable {
                    UIPasteboard.general.string = fingerprint
                    copied += 1
                }
            }
        }
    }

    private func Fact(_ label: String, value: some View) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.muted)

            Spacer(minLength: dimensions.spacing.space16)

            value
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var Links: some View {
        if let url = origin.url {
            VStack(spacing: dimensions.spacing.space8) {
                Action("Open in Browser", icon: "safari") { openURL(url) }
                Action("Copy Link", icon: "link") {
                    UIPasteboard.general.string = url.absoluteString
                    copied += 1
                }
            }
        }
    }

    private func Action(_ title: String, icon: String, perform: @escaping () -> Void)
        -> some View
    {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: icon)
            Text(title)
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .fontWeight(.medium)
        .foregroundStyle(.brandText)
        .padding(dimensions.spacing.space12)
        .background(
            .brandText.opacity(Layout.codeFill),
            in: .rect(cornerRadius: dimensions.radius.radius12)
        )
        .tappable(action: perform)
    }
}
