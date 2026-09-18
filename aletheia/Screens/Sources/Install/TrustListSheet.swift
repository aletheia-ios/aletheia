//
//  TrustListSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct TrustListSheet: View {
    let url: URL
    var onAdded: (SourceList) -> Void = { _ in }

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var failure: Failure?
    @State private var isWorking = false

    init(url: URL, onAdded: @escaping (SourceList) -> Void = { _ in }) {
        self.url = url
        self.onAdded = onAdded
    }

    private var shownFailure: Failure? { failure }

    private var isBusy: Bool { isWorking }

    private enum Layout {
        static let crest: CGFloat = 64
        static let crestGlyph: CGFloat = 28
        static let glyphColumn: CGFloat = 28
        static let fillOpacity: Double = 0.05
        static let borderOpacity: Double = 0.25
        static let overlineTracking: CGFloat = 1.2
    }

    private var isEncrypted: Bool { url.scheme == "https" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: dimensions.spacing.space24) {
                    Crest

                    VStack(spacing: dimensions.spacing.space8) {
                        Identity

                        if !isEncrypted {
                            Banner(
                                "Not sent securely",
                                message:
                                    "Anyone on your network can alter what this source list sends you",
                                systemImage: "lock.open.fill",
                                tone: .warning
                            )
                        }
                    }

                    Consequences

                    if let shownFailure {
                        Banner(
                            title: Text(shownFailure.title),
                            message: Text(shownFailure.sentence),
                            systemImage: "exclamationmark.triangle.fill",
                            tone: .danger
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Action
                }
                .animation(.smooth(duration: 0.25), value: shownFailure)
                .padding(dimensions.screenMargin)
            }
            .navigationTitle("Add Source List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var Crest: some View {
        VStack(spacing: dimensions.spacing.space12) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: Layout.crestGlyph, weight: .semibold))
                .foregroundStyle(Palette.Tone.warning.text)
                .frame(width: Layout.crest, height: Layout.crest)
                .background(Palette.Tone.warning.subtle, in: .circle)
                .overlay {
                    Circle()
                        .strokeBorder(.warning.opacity(Layout.borderOpacity), lineWidth: 1)
                }

            Text("Only add source lists you trust")
                .font(.title3)
                .fontWeight(.semibold)

            Text("A source list decides what code Aletheia runs to read from websites.")
                .font(.footnote)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var Identity: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text("PUBLISHED BY")
                .font(.caption2)
                .fontWeight(.semibold)
                .tracking(Layout.overlineTracking)
                .foregroundStyle(.secondary)

            HStack(spacing: dimensions.spacing.space8) {
                Image(systemName: isEncrypted ? "lock.fill" : "lock.open.fill")
                    .font(.footnote)
                    .foregroundStyle(isEncrypted ? Palette.Tone.success.text : .danger)

                Text(url.host() ?? url.absoluteString)
                    .font(.callout)
                    .fontWeight(.medium)
                    .monospaced()
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Text(url.absoluteString)
                .font(.caption2)
                .monospaced()
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space16)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
    }

    private var Consequences: some View {
        VStack(spacing: dimensions.spacing.space8) {
            Consequence(
                "chevron.left.forwardslash.chevron.right",
                title: "Runs its code in Aletheia",
                detail: "Every source it publishes searches and reads on your behalf.")

            Consequence(
                "arrow.trianglehead.2.clockwise",
                title: "Can change what it ships",
                detail: "Updates come from here, and you choose when to install them.")
        }
    }

    private func Consequence(_ glyph: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Image(systemName: glyph)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: Layout.glyphColumn)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12)
        )
    }

    private var Action: some View {
        Button {
            Task { await add() }
        } label: {
            Group {
                if isBusy {
                    ProgressView().controlSize(.small).tint(.onBrand)
                } else {
                    Text(shownFailure == nil ? "Add Source List" : "Try Again")
                        .contentTransition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .tint(.brand)
        .disabled(isBusy)
    }

    private func add() async {
        isWorking = true
        defer { isWorking = false }

        do {
            let list = try await compositor.lists.add(url: url)
            onAdded(list)
            dismiss()
        } catch {
            AppLog.shared.log("source list addition failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Add Source List")
        }
    }
}
