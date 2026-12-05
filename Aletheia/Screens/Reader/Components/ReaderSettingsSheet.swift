//
//  ReaderSettingsSheet.swift
//  Aletheia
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

    private enum Layout {
        static let paddingStep: CGFloat = 2
    }

    var body: some View {
        Content
            .readerSheet(Text("Settings"), subtitle: Text("Saved across all your series"))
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
        ReaderSheetCard {
            IncognitoToggles(mode: Binding(get: { incognitoMode }, set: onIncognitoMode))
                .font(.subheadline)
                .fontWeight(.semibold)

            Text(incognitoMode.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .tint(Palette.brand)
        .animation(.settle, value: incognitoMode)
    }

    fileprivate func PaddingRow(_ configuration: ReaderConfiguration) -> some View {
        let padding = configuration.horizontalPadding
        let active = configuration.mode.isContinuous
        return ReaderSheetCard {
            ReaderSliderHeader(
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
        .opacity(active ? 1 : ReaderSheetStyle.inactiveOpacity)
    }

    fileprivate func TintRow(_ tint: Double) -> some View {
        ReaderSheetCard {
            ReaderSliderHeader(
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
        ReaderSheetCard {
            ReaderSliderHeader(
                "Preload",
                "Pages loaded either side of the current one. More is smoother but uses more data.",
                value: "\(count)"
            )

            Slider(
                value: Binding(
                    get: { Double(count) },
                    set: { onPreload(Int($0.rounded())) }
                ),
                in: Double(
                    ReaderConfiguration.Defaults.minPrefetchCount)...Double(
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
        ReaderSheetCard {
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

    fileprivate func Bound(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
