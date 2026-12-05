//
//  ReaderPreferencesScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/9/2026.
//

import SwiftUI

struct ReaderPreferencesScreen: View {
    @AppStorage(ReaderSettings.incognitoModeKey) private var incognitoMode: IncognitoMode = .off
    @State private var horizontalPadding = ReaderSettings.standard.horizontalPadding
    @State private var chromeTint = ReaderSettings.standard.chromeTint
    @State private var prefetchCount = ReaderSettings.standard.prefetchCount
    @State private var keepScreenOn = ReaderSettings.standard.keepScreenOn

    private enum Layout {
        static let paddingStep: CGFloat = 2
    }

    var body: some View {
        Form {
            Section {
                IncognitoToggles(mode: $incognitoMode)
            } header: {
                Text("Privacy")
            } footer: {
                Text(incognitoMode.summary)
            }

            Section {
                VStack(alignment: .leading) {
                    LabeledContent("Side Padding", value: "\(Int(horizontalPadding))")

                    Slider(
                        value: $horizontalPadding,
                        in: 0...ReaderConfiguration.Defaults.maxHorizontalPadding,
                        step: Layout.paddingStep
                    ) {
                        Text("Side Padding")
                    }
                    .accessibilityValue("\(Int(horizontalPadding))")
                }

                VStack(alignment: .leading) {
                    LabeledContent("Preload", value: "\(prefetchCount)")

                    Slider(
                        value: Binding(
                            get: { Double(prefetchCount) },
                            set: { prefetchCount = Int($0.rounded()) }
                        ),
                        in: Double(
                            ReaderConfiguration.Defaults.minPrefetchCount)...Double(
                                ReaderConfiguration.Defaults.maxPrefetchCount
                            ),
                        step: 1
                    ) {
                        Text("Preload")
                    }
                    .accessibilityValue("\(prefetchCount)")
                }

                Toggle("Keep Screen On", isOn: $keepScreenOn)
            } header: {
                Text("Reading")
            } footer: {
                Text(
                    "Side Padding applies to Infinite Scroll. Preloading more pages uses more data."
                )
            }

            Section {
                VStack(alignment: .leading) {
                    LabeledContent("Menu Darkness", value: ReaderConfiguration.darkness(chromeTint))

                    Slider(
                        value: $chromeTint,
                        in: 0...ReaderConfiguration.Defaults.maxChromeTint
                    ) {
                        Text("Menu Darkness")
                    }
                    .accessibilityValue(ReaderConfiguration.darkness(chromeTint))
                }
            } header: {
                Text("Interface")
            } footer: {
                Text("Controls how dark the reader menu appears over the page.")
            }
        }
        .navigationTitle("Reader")
        .navigationSubtitle("Reading controls and privacy")
        .animation(.settle, value: incognitoMode)
        .onChange(of: horizontalPadding) { _, value in
            ReaderSettings.standard.horizontalPadding = value
        }
        .onChange(of: chromeTint) { _, value in
            ReaderSettings.standard.chromeTint = value
        }
        .onChange(of: prefetchCount) { _, value in
            ReaderSettings.standard.prefetchCount = value
        }
        .onChange(of: keepScreenOn) { _, value in
            ReaderSettings.standard.keepScreenOn = value
        }
    }
}
