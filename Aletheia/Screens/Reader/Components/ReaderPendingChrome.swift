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

    private enum Layout {
        static let disabledOpacity: Double = 0.35
        static let placeholderWidth: CGFloat = 84
        static let placeholderHeight: CGFloat = 12
        static let placeholderFill: Double = 0.12
        static let controls: CGFloat = 116
    }

    private var surface: Glass {
        .chrome(tint: ReaderSettings.standard.chromeTint)
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Header

            Spacer(minLength: 0)

            Satellites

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

                Icon("xmark")
                    .frame(width: dimensions.size.control, height: dimensions.size.control)
                    .glassEffect(surface, in: .circle)
                    .contentShape(.circle)
                    .tappable(action: onDismiss)
                    .accessibilityLabel("Close")
            }
        }
    }

    fileprivate var Identity: some View {
        Capsule()
            .fill(.white.opacity(Layout.placeholderFill))
            .frame(width: Layout.placeholderWidth, height: Layout.placeholderHeight)
            .shimmer()
            .padding(.horizontal, dimensions.spacing.space12)
            .frame(height: dimensions.size.control)
            .glassEffect(surface, in: .capsule)
    }

    fileprivate var Satellites: some View {
        HStack(spacing: 0) {
            Satellite("info", label: "Series info", action: onInfo)
            Spacer(minLength: 0)
            Satellite("bubble", label: "Comments", action: onComments)
        }
    }

    fileprivate var Controls: some View {
        VStack(spacing: dimensions.spacing.space12) {
            HStack(spacing: dimensions.spacing.space12) {
                Icon("chevron.left")
                    .opacity(Layout.disabledOpacity)
                Capsule()
                    .fill(.white.opacity(Layout.placeholderFill))
                    .frame(height: ChromeMetrics.track)
                    .shimmer()
                Icon("chevron.right")
                    .opacity(Layout.disabledOpacity)
            }

            Capsule()
                .fill(.white.opacity(Layout.placeholderFill))
                .frame(width: Layout.placeholderWidth / 2, height: Layout.placeholderHeight)
                .shimmer()
        }
        .padding(dimensions.spacing.space16)
        .frame(maxWidth: .infinity)
        .frame(height: Layout.controls)
        .glassEffect(surface, in: .rect(cornerRadius: dimensions.radius.radius28))
    }

    fileprivate func Satellite(
        _ name: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        GlassEffectContainer {
            Icon(name)
                .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                .glassEffect(surface, in: .circle)
                .contentShape(.circle)
                .tappable(action: action)
                .accessibilityLabel(label)
                .disabled(!hasModel)
                .opacity(hasModel ? 1 : Layout.disabledOpacity)
        }
    }

    fileprivate func Waiting(_ name: String) -> some View {
        Icon(name)
            .frame(width: dimensions.size.control, height: dimensions.size.control)
            .glassEffect(surface, in: .circle)
            .opacity(Layout.disabledOpacity)
            .accessibilityHidden(true)
    }

    fileprivate func Icon(_ name: String) -> some View {
        ChromeIcon(name)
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
