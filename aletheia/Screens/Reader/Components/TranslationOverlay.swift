//
//  TranslationOverlay.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

struct TranslationOverlay: View {
    let engine: ReaderEngine
    let translation: TranslationStore

    let engineChoice: TranslationEngine
    let incognitoMode: IncognitoMode

    var onWand: () -> Void
    var onUndo: () -> Void
    var onErase: () -> Void
    var onList: () -> Void
    var onEngine: () -> Void
    var onSettings: () -> Void
    var onDone: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let disabledOpacity: Double = 0.35
        static let glyphHeight: CGFloat = 18
        static let settle: Animation = .snappy(duration: 0.25)
    }

    private var surface: Glass {
        .chrome(tint: engine.configuration.chromeTint)
    }

    var body: some View {
        VStack(spacing: 0) {
            Header

            Spacer(minLength: 0)

            Tools
        }
        .padding(dimensions.screenMargin)
        .environment(\.colorScheme, .dark)
        .animation(Layout.settle, value: translation.isEmpty)
        .animation(Layout.settle, value: translation.canUndo)
        .animation(Layout.settle, value: translation.wanding)
    }

    private var Header: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                Identity

                Spacer(minLength: 0)

                ChromeCircular(
                    "gearshape", tint: engine.configuration.chromeTint, action: onSettings)
                    .accessibilityValue("Incognito: \(incognitoMode.label)")

                ChromeCircular(
                    "xmark", tint: engine.configuration.chromeTint, action: onDone)
            }
        }
        .overlay(alignment: .topTrailing) {
            ReaderIncognitoBadge(mode: incognitoMode)
                .offset(
                    x: -(dimensions.size.control + dimensions.spacing.space8)
                        + ReaderIncognitoBadge.overhang,
                    y: -ReaderIncognitoBadge.overhang
                )
        }
    }

    private var Identity: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Glyph

            Text(engineChoice.label)
                .font(.subheadline)
                .fontWeight(.semibold)

            ChromeIcon("chevron.down")
                .font(.caption)
        }
        .padding(.horizontal, dimensions.spacing.space12)
        .frame(height: dimensions.size.control)
        .glassEffect(surface, in: .capsule)
        .contentShape(.capsule)
        .tappable(action: onEngine)
    }

    @ViewBuilder
    private var Glyph: some View {
        if let icon = engineChoice.icon {
            Image(ImageResource(name: icon, bundle: .main))
                .resizable()
                .scaledToFit()
                .frame(height: Layout.glyphHeight)
        } else {
            ChromeIcon(engineChoice.symbol)
        }
    }

    private var Tools: some View {
        HStack(spacing: 0) {
            GlassEffectContainer(spacing: dimensions.spacing.space8) {
                HStack(spacing: dimensions.spacing.space4) {
                    Wand
                    Undo
                    Erase
                }
                .padding(.horizontal, dimensions.spacing.space4)
                .glassEffect(surface, in: .capsule)
                .contentShape(.capsule)
            }

            Spacer(minLength: 0)

            GlassEffectContainer(spacing: dimensions.spacing.space8) {
                List
                    .padding(.horizontal, dimensions.spacing.space4)
                    .glassEffect(surface, in: .capsule)
                    .contentShape(.capsule)
            }
        }
    }

    private var Wand: some View {
        ChromeAction("wand.and.sparkles", label: "Wand", action: onWand)
            .symbolEffect(
                .variableColor.iterative.reversing,
                options: .repeating,
                isActive: translation.wanding
            )
    }

    private var Undo: some View {
        ChromeAction("arrow.uturn.backward", label: "Undo", action: onUndo)
            .disabled(!translation.canUndo)
            .opacity(translation.canUndo ? 1 : Layout.disabledOpacity)
    }

    private var Erase: some View {
        ChromeAction("trash", label: "Clear Translations", action: onErase)
            .disabled(translation.isEmpty)
            .opacity(translation.isEmpty ? Layout.disabledOpacity : 1)
    }

    private var List: some View {
        ChromeAction("list.bullet", label: "Translation List", action: onList)
            .disabled(translation.isEmpty)
            .opacity(translation.isEmpty ? Layout.disabledOpacity : 1)
    }
}
