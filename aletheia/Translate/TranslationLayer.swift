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
    @State private var flashing = false
    @State private var wanded: UUID?
    @Namespace private var glass

    private enum Layout {
        static let merge: CGFloat = 24
        static let shrink: CGFloat = 0.5
        static let inset: CGFloat = 0.25
        static let dim: Double = 0.4
        static let noticeSpacing: CGFloat = 2
        static let threshold: CGFloat = 8
        static let flashWidth: CGFloat = 6
        static let flashGlow: CGFloat = 8
        static let flashDuration: Double = 0.28
        static let flashCount = 6
    }

    var body: some View {
        GeometryReader { geo in
            if store.mode == .painting {
                Color.clear
                    .contentShape(.rect)
                    .gesture(paint(in: geo.size))
            }

            Color.black
                .opacity(store.drawing ? Layout.dim : 0)
                .allowsHitTesting(false)
                .animation(.settle, value: store.drawing)

            GlassEffectContainer(spacing: Layout.merge) {
                ZStack {
                    ForEach(store.droplets(for: page)) { droplet in
                        Menu {
                            Button("Try Again", systemImage: "arrow.clockwise") {
                                retry(droplet)
                            }

                            Button("Delete", systemImage: "trash", role: .destructive) {
                                store.remove(droplet.id, from: page)
                            }
                        } label: {
                            Blob(droplet, in: geo.size)
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .glassEffectID(droplet.id, in: glass)
                        .glassEffectTransition(.materialize)
                        .position(
                            x: bounds(of: droplet, in: geo.size).midX,
                            y: bounds(of: droplet, in: geo.size).midY
                        )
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
            }
            .allowsHitTesting(true)
            .environment(\.colorScheme, .light)
            .animation(.settle, value: store.droplets(for: page))
            .onChange(of: store.wand) { _, request in
                guard
                    let request,
                    request.id != wanded,
                    request.pages.contains(page),
                    geo.size.width > 0,
                    geo.size.height > 0
                else { return }

                wanded = request.id
                wand(in: geo.size)
            }
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded { store.mode = store.mode.toggled },
            isEnabled: store.mode.isActive
        )
        .onChange(of: store.focused) { _, id in
            guard let id, store.droplets(for: page).contains(where: { $0.id == id }) else { return }
            flash()
        }
        .translationTask(configuration) { session in
            await translate(with: session)
        }
    }

    private func flash() {
        guard !reduceMotion else {
            store.focused = nil
            return
        }

        withAnimation(
            .easeInOut(duration: Layout.flashDuration)
                .repeatCount(Layout.flashCount, autoreverses: true)
        ) {
            flashing = true
        } completion: {
            flashing = false
            store.focused = nil
        }
    }

    private func bounds(of droplet: Droplet, in size: CGSize) -> CGRect {
        DropletShape(strokes: droplet.strokes, brush: droplet.brush)
            .path(in: CGRect(origin: .zero, size: size))
            .boundingRect
    }

    private func Blob(_ droplet: Droplet, in size: CGSize) -> some View {
        let bounds = bounds(of: droplet, in: size)
        let inset = min(
            droplet.brush * size.width,
            min(bounds.width, bounds.height) * Layout.inset
        )

        let shape = DropletShape(
            strokes: droplet.strokes,
            brush: droplet.brush,
            canvas: CGRect(origin: CGPoint(x: -bounds.minX, y: -bounds.minY), size: size)
        )

        return Phase(droplet.phase)
            .transition(.replace(reduceMotion: reduceMotion))
            .padding(inset)
            .frame(width: bounds.width, height: bounds.height)
            .glassEffect(.regular, in: shape)
            .overlay {
                shape
                    .stroke(Palette.brandText, lineWidth: Layout.flashWidth)
                    .shadow(color: Palette.brand, radius: Layout.flashGlow)
                    .opacity(flashing && store.focused == droplet.id ? 1 : 0)
            }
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
            Notice("text.badge.xmark", "No text found")

        case .unavailable(let language):
            Notice(
                "questionmark.bubble",
                language.map { "\($0) isn't downloaded" } ?? "Language not recognised"
            )

        case .failed(let error):
            Notice(error.glyph, error.sentence)
        }
    }

    private func Notice(_ symbol: String, _ sentence: String) -> some View {
        VStack(spacing: Layout.noticeSpacing) {
            Image(systemName: symbol)
                .font(.caption)

            Text(sentence)
                .font(.caption2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(Layout.shrink)
        }
        .foregroundStyle(.secondary)
    }

    private func paint(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: Layout.threshold)
            .onChanged { value in
                guard size.width > 0, size.height > 0 else { return }

                store.drawing = true
                stroke.append(
                    CGPoint(
                        x: value.location.x / size.width,
                        y: value.location.y / size.height
                    )
                )
            }
            .onEnded { _ in
                store.drawing = false
                guard !stroke.isEmpty else { return }
                commit(stroke, in: size)
                stroke = []
            }
    }

    private func commit(_ stroke: [CGPoint], in size: CGSize) {
        resolve(store.commit(stroke, on: page, in: size))
    }

    private func retry(_ droplet: Droplet) {
        store.update(droplet.id, on: page, to: .reading)
        resolve(droplet)
    }

    private func found(in panel: UIImage) async -> [[CGPoint]] {
        do {
            let strokes = try await BubbleFinder.shared.find(in: panel)

            AppLog.shared.log(
                strokes.isEmpty
                    ? "wand found nothing on ch\(page.chapter)p\(page.index)"
                    : "wand found \(strokes.count) bubble(s) on ch\(page.chapter)p\(page.index)",
                category: "translate"
            )

            return strokes
        } catch {
            AppLog.shared.log("wand failed - \(error)", level: .error, category: "translate")
            return []
        }
    }

    private func wand(in size: CGSize) {
        guard let panel = panel() else { return }

        Task {
            store.beginWand()

            let generation = store.generation
            let strokes = await found(in: panel)

            let stale = store.generation != generation || !store.mode.isActive
            let placed =
                strokes.isEmpty || stale ? [] : store.commit(strokes, on: page, in: size)

            store.endWand()

            AppLog.shared.log(
                "layer \(Int(size.width))x\(Int(size.height))pt, "
                    + "panel \(Int(panel.size.width))x\(Int(panel.size.height))pt, "
                    + "\(strokes.count) stroke(s) -> \(placed.count) droplet(s)",
                level: .debug,
                category: "wand"
            )

            for droplet in placed {
                let box = bounds(of: droplet, in: size).standardized
                AppLog.shared.log(
                    "droplet \(box.isNull || box.isInfinite ? "null" : "\(box)") "
                        + "from \(droplet.strokes.reduce(0) { $0 + $1.count }) pt(s)",
                    level: .debug,
                    category: "wand"
                )
            }

            await resolve(placed)
        }
    }

    private func resolve(_ droplet: Droplet) {
        Task { await resolve([droplet]) }
    }

    private func resolve(_ droplets: [Droplet]) async {
        guard let panel = panel() else {
            for droplet in droplets {
                store.update(droplet.id, on: page, to: .failed(.notDrawable))
            }
            return
        }

        var read: [(id: Droplet.ID, text: String)] = []
        let clock = ContinuousClock()
        let opened = clock.now

        for droplet in droplets {
            guard let text = await store.read(droplet, on: page, from: panel) else { continue }
            read.append((droplet.id, text))
        }

        AppLog.shared.log(
            "read \(read.count) of \(droplets.count) in \(clock.now - opened)",
            level: .debug,
            category: "wand"
        )

        guard !read.isEmpty else { return }

        guard
            let language = TranslationConfiguration.expected
                ?? TranslationStore.language(of: read.map(\.text).joined(separator: " "))
        else {
            AppLog.shared.log("no language recognised in the text", category: "translate")
            for entry in read { store.update(entry.id, on: page, to: .unavailable(nil)) }
            return
        }

        guard let translator = store.translator(for: TranslationConfiguration.engine) else {
            await apple(read.map(\.id), language: language)
            return
        }

        await send(read, language: language, using: translator)
    }

    private func apple(_ ids: [Droplet.ID], language: Locale.Language) async {
        let status = await LanguageAvailability().status(
            from: language,
            to: TranslationConfiguration.target
        )

        let name = TranslationConfiguration.name(of: language)

        guard status == .installed else {
            AppLog.shared.log("no \(name) pack downloaded", category: "translate")
            for id in ids { store.update(id, on: page, to: .unavailable(name)) }
            return
        }

        request(language)
    }

    private func send(
        _ read: [(id: Droplet.ID, text: String)],
        language: Locale.Language,
        using translator: any Translator
    ) async {
        let engine = TranslationConfiguration.engine

        do {
            let translated = try await translator.translate(read.map(\.text), from: language)

            guard translated.count == read.count else {
                AppLog.shared.log(
                    "\(engine.label) returned \(translated.count) of \(read.count)",
                    level: .error,
                    category: "translate"
                )
                for entry in read {
                    store.update(entry.id, on: page, to: .failed(.untranslatable))
                }
                return
            }

            AppLog.shared.log(
                "\(engine.label) translated \(read.count) bubble(s) from \(language.minimalIdentifier)",
                category: "translate"
            )

            for (entry, text) in zip(read, translated) {
                store.update(entry.id, on: page, to: .done(text))
            }
        } catch let error as TranslationError {
            AppLog.shared.log(
                "\(engine.label) failed - \(error)", level: .error, category: "translate")
            for entry in read { store.update(entry.id, on: page, to: .failed(error)) }
        } catch {
            AppLog.shared.log(
                "\(engine.label) failed - \(error)", level: .error, category: "translate")
            for entry in read { store.update(entry.id, on: page, to: .failed(.untranslatable)) }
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
