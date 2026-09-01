//
//  AcknowledgementsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 1/9/2026.
//

import SwiftUI

struct AcknowledgementsScreen: View {
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let mark: CGFloat = 24
        static let fillOpacity: Double = 0.1
    }

    private static func detail(for tracker: Tracker) -> String {
        switch tracker {
        case .mangaBaka:
            "Series descriptions and cover art, kept on this device under MangaBaka's data licence, which allows it with attribution for non-commercial use."

        case .anilist:
            "Series descriptions, tags and publication status, kept on this device."

        case .myAnimeList:
            "Publication status and content ratings, kept on this device. Descriptions stay on MyAnimeList and are only ever shown live."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Series Data")

                    ForEach(Tracker.allCases) { tracker in
                        Supplier(tracker, Self.detail(for: tracker))
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .navigationTitle("Acknowledgements")
        .navigationSubtitle("Who supplies the series data you see")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension AcknowledgementsScreen {
    fileprivate func Supplier(_ tracker: Tracker, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                Image(tracker.icon)
                    .resizable()
                    .frame(width: Layout.mark, height: Layout.mark)
                    .clipShape(.rect(cornerRadius: dimensions.radius.radius4, style: .continuous))

                Text(tracker.name)
                    .font(.subheadline.weight(.semibold))
            }

            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let url = URL(string: "https://\(tracker.host)") {
                Link(destination: url) {
                    HStack(spacing: dimensions.spacing.space4) {
                        Text(tracker.host)

                        Image(systemName: "arrow.up.right")
                    }
                    .font(.caption.weight(.medium))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }
}

#Preview {
    NavigationStack {
        AcknowledgementsScreen()
    }
}
