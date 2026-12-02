//
//  ReaderPendingChrome.swift
//  Aletheia
//
//  Created by Angelo Carasig on 11/9/2026.
//

import SwiftUI

struct ReaderPendingChrome: View {
    var hasModel: Bool
    var onInfo: () -> Void
    var onComments: () -> Void
    var onDismiss: () -> Void

    @Environment(\.dimensions) private var dimensions

    private var tint: Double {
        ReaderSettings.standard.chromeTint
    }

    private var surface: Glass {
        .chrome(tint: tint)
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Header

            Spacer(minLength: 0)

            ChromeSatellites(tint: tint, onInfo: onInfo, onComments: onComments)
                .disabled(!hasModel)
                .opacity(hasModel ? 1 : ChromeMetrics.disabledOpacity)

            Controls
        }
        .padding(dimensions.screenMargin)
        .environment(\.colorScheme, .dark)
    }
}

extension ReaderPendingChrome {
    fileprivate var Header: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                Waiting("book.closed")

                Identity

                Spacer(minLength: 0)

                Waiting("gearshape")

                ChromeCircular("xmark", tint: tint, label: "Close", action: onDismiss)
            }
        }
    }

    fileprivate var Identity: some View {
        ChromePlaceholder()
            .padding(.horizontal, dimensions.spacing.space12)
            .frame(height: dimensions.size.control)
            .glassEffect(surface, in: .capsule)
    }

    fileprivate var Controls: some View {
        ChromePanel(tint: tint) {
            HStack(spacing: dimensions.spacing.space12) {
                ChromeStep(
                    "chevron.backward", label: "Previous Chapter", enabled: false, action: {})
                ChromePlaceholder(width: nil, height: ChromeMetrics.track)
                ChromeStep(
                    "chevron.forward", label: "Next Chapter", enabled: false, action: {})
            }
        } bottom: {
            ChromePlaceholder(width: ChromeMetrics.placeholderWidth / 2)
                .frame(maxWidth: .infinity, minHeight: dimensions.touchTarget)
        }
    }

    fileprivate func Waiting(_ name: String) -> some View {
        ChromeIcon(name)
            .frame(width: dimensions.size.control, height: dimensions.size.control)
            .glassEffect(surface, in: .circle)
            .opacity(ChromeMetrics.disabledOpacity)
            .accessibilityHidden(true)
    }
}

#if DEBUG
    private struct ReaderPendingPreview: View {
        let hasModel: Bool

        var body: some View {
            ZStack {
                Color.black
                    .ignoresSafeArea()

                ReaderSkeleton()

                ReaderPendingChrome(
                    hasModel: hasModel,
                    onInfo: {},
                    onComments: {},
                    onDismiss: {}
                )
            }
        }
    }

    #Preview("Loading") {
        ReaderPendingPreview(hasModel: true)
    }

    #Preview("Before the model lands") {
        ReaderPendingPreview(hasModel: false)
    }
#endif
