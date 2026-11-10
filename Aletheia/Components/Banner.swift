//
//  Banner.swift
//  Aletheia
//
//  Created by Angelo Carasig on 11/8/2026.
//

import SwiftUI

struct Banner: View {
    private let title: Text
    private let message: Text?
    private let systemImage: String?
    private let tone: Palette.Tone
    private let progress: Double?
    private let accessory: AnyView?
    private let action: (() -> Void)?

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let messageOpacity: Double = 0.8
    }

    init(
        _ title: LocalizedStringKey,
        message: LocalizedStringKey? = nil,
        systemImage: String? = nil,
        tone: Palette.Tone = .warning,
        progress: Double? = nil,
        accessory: AnyView? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = Text(title)
        self.message = message.map { Text($0) }
        self.systemImage = systemImage
        self.tone = tone
        self.progress = progress
        self.accessory = accessory
        self.action = action
    }

    init(
        title: Text,
        message: Text? = nil,
        systemImage: String? = nil,
        tone: Palette.Tone = .warning,
        progress: Double? = nil,
        accessory: AnyView? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.tone = tone
        self.progress = progress
        self.accessory = accessory
        self.action = action
    }

    var body: some View {
        Content
            .accessibilityElement(children: .combine)
            .modifier(Tap(action: action))
    }

    private var Content: some View {
        HStack(spacing: dimensions.spacing.space12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
            }

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                title
                    .font(.subheadline)
                    .fontWeight(.medium)

                if let message {
                    message
                        .font(.caption)
                        .opacity(Layout.messageOpacity)
                }

                if let progress {
                    ProgressView(value: min(max(progress, 0), 1))
                        .progressViewStyle(.linear)
                        .tint(tone.text)
                        .opacity(Layout.messageOpacity)
                        .padding(.top, dimensions.spacing.space2)
                }
            }
            .multilineTextAlignment(.leading)

            Spacer(minLength: 0)

            if let accessory {
                accessory
            } else if action != nil {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
            }
        }
        .foregroundStyle(tone.text)
        .padding(.horizontal, dimensions.spacing.space16)
        .padding(.vertical, dimensions.spacing.space12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            tone.subtle,
            in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
        )
    }

    private struct Tap: ViewModifier {
        let action: (() -> Void)?

        func body(content: Content) -> some View {
            if let action {
                content
                    .contentShape(.rect)
                    .tappable(action: action)
            } else {
                content
            }
        }
    }
}
