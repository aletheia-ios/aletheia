//
//  ReaderSettingsSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSettingsSheet: View {
    let engine: ReaderEngine
    let incognitoMode: IncognitoMode

    var onIncognitoMode: (IncognitoMode) -> Void
    var onPadding: (CGFloat) -> Void
    var onTint: (Double) -> Void
    var onKeepScreenOn: (Bool) -> Void
    var onPreload: (Int) -> Void

    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    private enum Layout {
        static let fillOpacity: Double = 0.08
        static let pillOpacity: Double = 0.12
        static let disabledOpacity: Double = 0.6
        static let paddingStep: CGFloat = 2
    }

    var body: some View {
        NavigationStack {
            Content
                .navigationTitle("Settings")
                .navigationSubtitle(Text("Saved across all your series"))
                .navigationBarTitleDisplayMode(.inline)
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
}

// MARK: - Content

extension ReaderSettingsSheet {
    fileprivate var Content: some View {
        let configuration = engine.configuration
        return ScrollView {
            VStack(spacing: dimensions.spacing.space8) {
                IncognitoRow
                PaddingRow(configuration)
                TintRow(configuration.chromeTint)
                PreloadRow(configuration.prefetchCount)
                AwakeRow(configuration.keepScreenOn)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space8)
            .padding(.bottom, dimensions.spacing.space24)
        }
        .scrollContentBackground(.hidden)
    }

    fileprivate var IncognitoRow: some View {
        Card {
            HStack {
                Text("Incognito Mode")
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Spacer(minLength: dimensions.spacing.space8)

                Image(systemName: incognitoMode == .off ? "eye" : "eye.slash")
                    .foregroundStyle(incognitoMode == .off ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.privacy))
            }

            Picker(
                "Incognito Mode",
                selection: Binding(get: { incognitoMode }, set: onIncognitoMode)
            ) {
                ForEach(IncognitoMode.allCases) { mode in
                    Text(mode.pickerLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .tint(Palette.privacy)

            Text(incognitoMode.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if incognitoMode != .off {
                Text("Saved panels and Mark as Completed still save.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    fileprivate func PaddingRow(_ configuration: ReaderConfiguration) -> some View {
        let padding = configuration.horizontalPadding
        let active = configuration.mode.isContinuous
        return Card {
            SliderHeader(
                "Side Padding",
                active
                    ? "Adds space beside the page."
                    : "Applies in Infinite Scroll.",
                value: "\(Int(padding))"
            )

            Slider(
                value: Binding(get: { padding }, set: onPadding),
                in: 0...ReaderConfiguration.Defaults.maxHorizontalPadding,
                step: Layout.paddingStep
            ) {
                Text("Side Padding")
            } minimumValueLabel: {
                Bound("rectangle.portrait")
            } maximumValueLabel: {
                Bound("rectangle.compress.vertical")
            }
            .tint(Palette.brand)
        }
        .opacity(active ? 1 : Layout.disabledOpacity)
    }

    fileprivate func TintRow(_ tint: Double) -> some View {
        Card {
            SliderHeader(
                "Menu Darkness",
                "How dark the reader's menu glass is over the page.",
                value: ReaderConfiguration.darkness(tint)
            )

            Slider(
                value: Binding(get: { tint }, set: onTint),
                in: 0...ReaderConfiguration.Defaults.maxChromeTint
            ) {
                Text("Menu Darkness")
            } minimumValueLabel: {
                Bound("sun.max")
            } maximumValueLabel: {
                Bound("moon")
            }
            .tint(Palette.brand)
        }
    }

    fileprivate func PreloadRow(_ count: Int) -> some View {
        Card {
            SliderHeader(
                "Preload",
                "Pages loaded either side of the current one. More is smoother but uses more data.",
                value: "\(count)"
            )

            Slider(
                value: Binding(
                    get: { Double(count) },
                    set: { onPreload(Int($0.rounded())) }
                ),
                in: Double(ReaderConfiguration.Defaults.minPrefetchCount)...Double(
                    ReaderConfiguration.Defaults.maxPrefetchCount),
                step: 1
            ) {
                Text("Preload")
            } minimumValueLabel: {
                Bound("rectangle.portrait")
            } maximumValueLabel: {
                Bound("rectangle.portrait.on.rectangle.portrait")
            }
            .tint(Palette.brand)
        }
    }

    fileprivate func AwakeRow(_ keepScreenOn: Bool) -> some View {
        Card {
            Toggle(isOn: Binding(get: { keepScreenOn }, set: onKeepScreenOn)) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Text("Keep Screen On")
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    Text("The display will not sleep while you are reading.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .tint(Palette.brand)
    }

    fileprivate func Card(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            content()
        }
        .padding(dimensions.spacing.space16)
        .background {
            RoundedRectangle(cornerRadius: dimensions.radius.radius16)
                .fill(.primary.opacity(Layout.fillOpacity))
        }
    }

    fileprivate func Bound(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    fileprivate func SliderHeader(_ title: String, _ summary: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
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

            Text(value)
                .font(.footnote.monospacedDigit())
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .padding(.horizontal, dimensions.spacing.space8)
                .padding(.vertical, dimensions.spacing.space2)
                .background(.primary.opacity(Layout.pillOpacity), in: .capsule)
        }
    }
}
