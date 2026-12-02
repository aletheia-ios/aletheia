//
//  ReaderSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/12/2026.
//

import SwiftUI

enum ReaderSheetStyle {
    static let cardFill: Double = 0.08
    static let pillFill: Double = 0.12
    static let tileFill: Double = 0.1
    static let currentFill: Double = 0.15
    static let inactiveOpacity: Double = 0.6
}

private struct ReaderSheetFrame: ViewModifier {
    let title: Text?
    let subtitle: Text?

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        NavigationStack {
            titled(content)
                .toolbarTitleDisplayMode(.inline)
                .containerBackground(.clear, for: .navigation)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                            .labelStyle(.iconOnly)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private func titled(_ content: Content) -> some View {
        switch (title, subtitle) {
        case (let title?, let subtitle?):
            content.navigationTitle(title).navigationSubtitle(subtitle)
        case (let title?, nil):
            content.navigationTitle(title)
        case (nil, let subtitle?):
            content.navigationSubtitle(subtitle)
        case (nil, nil):
            content
        }
    }
}

extension View {
    func readerSheet(_ title: Text? = nil, subtitle: Text? = nil) -> some View {
        modifier(ReaderSheetFrame(title: title, subtitle: subtitle))
    }
}

struct ReaderSheetCard<Content: View>: View {
    @Environment(\.dimensions) private var dimensions

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            content
        }
        .padding(dimensions.spacing.space16)
        .background {
            RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                .fill(.primary.opacity(ReaderSheetStyle.cardFill))
        }
    }
}

struct ReaderSheetRow: View {
    @Environment(\.dimensions) private var dimensions

    let title: String
    let summary: String

    init(_ title: String, _ summary: String) {
        self.title = title
        self.summary = summary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)

            Text(summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ReaderSliderHeader: View {
    @Environment(\.dimensions) private var dimensions

    let title: String
    let summary: String
    let value: String

    init(_ title: String, _ summary: String, value: String) {
        self.title = title
        self.summary = summary
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            ReaderSheetRow(title, summary)

            Text(value)
                .font(.footnote.monospacedDigit())
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space2)
                .background(.primary.opacity(ReaderSheetStyle.pillFill), in: .capsule)
        }
    }
}
