//
//  TranslationLayer.swift
//  aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI
import Translation

struct TranslationLayer: View {
    let page: ReaderPage
    let store: TranslationStore
    let panel: () -> UIImage?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var stroke: [CGPoint] = []
    @State private var configuration: TranslationSession.Configuration?
    @Namespace private var glass

    private enum Layout {
        static let merge: CGFloat = 24
        static let shrink: CGFloat = 0.5
        static let inset: CGFloat = 0.25
    }

    var body: some View {
        GeometryReader { geo in
            if store.painting {
                Color.clear
                    .contentShape(.rect)
                    .gesture(paint(in: geo.size))
            }

            GlassEffectContainer(spacing: Layout.merge) {
                ForEach(store.droplets(for: page)) { droplet in
                    Blob(droplet, in: geo.size)
                        .glassEffectID(droplet.id, in: glass)
                        .glassEffectTransition(.materialize)
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                store.remove(droplet.id, from: page)
                            }
                        }
                }

                if !stroke.isEmpty {
                    Color.clear
                        .glassEffect(
                            .regular,
                            in: DropletShape(
                                strokes: [stroke],
                                brush: TranslationConfiguration.brush,
                                closed: false
                            )
                        )
                }
            }
            .allowsHitTesting(!store.painting)
            .environment(\.colorScheme, .light)
            .animation(.settle, value: store.droplets(for: page))
        }
        .translationTask(configuration) { session in
            await translate(with: session)
        }
    }

    private func Blob(_ droplet: Droplet, in size: CGSize) -> some View {
        let shape = DropletShape(strokes: droplet.strokes, brush: TranslationConfiguration.brush)
        let bounds = shape.path(in: CGRect(origin: .zero, size: size)).boundingRect
        let inset = min(
            TranslationConfiguration.brush * size.width,
            min(bounds.width, bounds.height) * Layout.inset
        )
        let region = bounds.insetBy(dx: inset, dy: inset)

        return Phase(droplet.phase)
            .transition(.replace(reduceMotion: reduceMotion))
            .frame(width: region.width, height: region.height)
            .position(x: region.midX, y: region.midY)
            .glassEffect(.regular.interactive(), in: shape)
            .contentShape(shape)
    }

    @ViewBuilder
    private func Phase(_ phase: Droplet.Phase) -> some View {
        switch phase {
        case .reading, .translating:
            ProgressView()
                .controlSize(.small)

        case .done(let text):
            Text(text)
                .font(.caption)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(Layout.shrink)

        case .blank:
            Image(systemName: "text.badge.xmark")
                .foregroundStyle(.secondary)

        case .unavailable:
            Image(systemName: "arrow.down.circle.dotted")
                .foregroundStyle(.secondary)

        case .failed:
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.secondary)
        }
    }

    private func paint(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard size.width > 0, size.height > 0 else { return }
                stroke.append(
                    CGPoint(
                        x: value.location.x / size.width,
                        y: value.location.y / size.height
                    )
                )
            }
            .onEnded { _ in
                guard !stroke.isEmpty else { return }
                commit(stroke, in: size)
                stroke = []
            }
    }

    private func commit(_ stroke: [CGPoint], in size: CGSize) {
        let droplet = store.commit(stroke, on: page, in: size)

        guard let panel = panel() else {
            store.update(droplet.id, on: page, to: .failed(.notDrawable))
            return
        }

        Task {
            guard let text = await store.read(droplet, on: page, from: panel) else { return }

            guard let language = TranslationStore.language(of: text) else {
                store.update(droplet.id, on: page, to: .unavailable)
                return
            }

            let status = await LanguageAvailability().status(
                from: language,
                to: TranslationConfiguration.target
            )

            guard status == .installed else {
                store.update(droplet.id, on: page, to: .unavailable)
                return
            }

            request(language)
        }
    }

    private func request(_ source: Locale.Language) {
        guard let configuration, configuration.source == source else {
            self.configuration = TranslationSession.Configuration(
                source: source,
                target: TranslationConfiguration.target
            )
            return
        }

        self.configuration?.invalidate()
    }

    private func translate(with session: TranslationSession) async {
        for (id, text) in store.pending(on: page) {
            do {
                let response = try await session.translate(text)
                store.update(id, on: page, to: .done(response.targetText))
            } catch {
                store.update(id, on: page, to: .failed(.untranslatable))
            }
        }
    }
}
