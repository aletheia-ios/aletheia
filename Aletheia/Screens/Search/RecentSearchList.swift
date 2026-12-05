//
//  RecentSearchList.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct RecentSearchList: View {
    let store: RecentSearches
    @Binding var entries: [String]
    let empty: LocalizedStringKey
    let onPick: (String) -> Void

    @Environment(\.dimensions) private var dimensions
    @State private var clears = 0
    @State private var picks = 0
    @State private var viewport: CGFloat = 0
    @State private var pitch: CGFloat = 0

    private enum Layout {
        static let emptyHeight: CGFloat = 160
        static let edgeFade = 0.7
        static let edgeShrink: CGFloat = 0.2
        static let edgeReach: CGFloat = 120
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader(title: "Recent") {
                if !entries.isEmpty {
                    Text("Clear")
                        .font(.subheadline)
                        .foregroundStyle(.muted)
                        .tappable {
                            store.clear()
                            entries = []
                            clears += 1
                        }
                }
            }

            if entries.isEmpty {
                UnavailableView("No Recent Searches", systemImage: "clock.arrow.circlepath") {
                    Text(empty)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: Layout.emptyHeight)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
            } else {
                ScrollView {
                    VStack(spacing: dimensions.spacing.space8) {
                        ForEach(entries, id: \.self) { entry in
                            Row(entry)
                                .onGeometryChange(for: CGFloat.self) {
                                    $0.size.height
                                } action: {
                                    pitch = $0 + dimensions.spacing.space8
                                }
                                .visualEffect { content, proxy in
                                    let bottom = proxy.bounds(of: .scrollView)?.height ?? 0
                                    let near =
                                        (proxy.frame(in: .scrollView).maxY - bottom)
                                        / Layout.edgeReach + 1
                                    let progress = min(max(near, 0), 1)
                                    return
                                        content
                                        .opacity(1 - progress * Layout.edgeFade)
                                        .scaleEffect(1 - progress * Layout.edgeShrink)
                                }
                        }
                        Color.clear
                            .frame(height: tail)
                    }
                    .scrollTargetLayout()
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    viewport = $0
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .all)
            }
        }
        .padding(.top, dimensions.spacing.space8)
        .animation(.settle, value: entries)
        .sensoryFeedback(.impact(weight: .heavy), trigger: clears)
        .sensoryFeedback(.impact(weight: .light), trigger: picks)
    }

    private var tail: CGFloat {
        guard pitch > 0 else { return Layout.edgeReach }
        let spare = (viewport - Layout.edgeReach).truncatingRemainder(dividingBy: pitch)
        return Layout.edgeReach + (spare < 0 ? spare + pitch : spare)
    }

    private func Row(_ entry: String) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.subheadline)
                .foregroundStyle(.muted)

            Text(entry)
                .font(.subheadline)
                .lineLimit(1)

            Spacer(minLength: 0)

            Image(systemName: "arrow.up.left")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.muted)
        }
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .contentShape(.rect)
        .tappable {
            picks += 1
            onPick(entry)
        }
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive) {
                store.remove(entry)
                entries = store.entries
            }
        }
    }
}
