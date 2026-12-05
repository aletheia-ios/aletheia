//
//  TranslationLayer.swift
//  Aletheia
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
                            Actions(droplet)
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
            .onChange(of: store.wand, initial: true) { answer(store.wand, in: geo.size) }
            .onChange(of: geo.size) { answer(store.wand, in: geo.size) }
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

    @ViewBuilder
    private func Actions(_ droplet: Droplet) -> some View {
        if let text = droplet.text {
            if case .read = droplet.phase {
                Section {
                    Button("Translate", systemImage: "translate") { translate(droplet) }
                }
            }

            let translation =
                if case .done(let translation) = droplet.phase { translation } else { String?.none }
            Section {
                Button("Read Aloud", systemImage: "speaker.wave.2") {
                    store.speak(translation ?? text)
                }
                Button(
                    translation == nil ? "Copy Text" : "Copy Translation", systemImage: "doc.on.doc"
                ) {
                    UIPasteboard.general.string = translation ?? text
                }
                Button("Copy Raw Text", systemImage: "text.alignleft") {
                    UIPasteboard.general.string = droplet.lines.joined(separator: "\n")
                }
            }
        }

        Section {
            Button("Try Again", systemImage: "arrow.clockwise") { retry(droplet) }
            Button("Delete", systemImage: "trash", role: .destructive) {
                store.remove(droplet.id, from: page)
            }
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
            Spinner()
                .font(.footnote)

        case .read:
            Image(systemName: "text.bubble")
                .font(.footnote)
                .foregroundStyle(.secondary)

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

    private func found(in panel: UIImage) async throws -> [[CGPoint]] {
        try await PanelDetector.shared.find(in: panel)
    }

    private func answer(_ request: TranslationStore.Wand?, in size: CGSize) {
        guard let request, size.width > 0, size.height > 0, store.claim(request, for: page)
        else { return }

        let found = store.droplets(for: page).filter { $0.origin == .found }
        guard found.isEmpty else {
            guard request.translates else { return }
            let read = found.compactMap { droplet -> (id: Droplet.ID, text: String)? in
                guard case .read = droplet.phase else { return nil }
                return store.translate(droplet.id, on: page).map { (droplet.id, $0) }
            }
            Task { await translate(read) }
            return
        }

        wand(in: size, translates: request.translates)
    }

    private func translate(_ droplet: Droplet) {
        guard let text = store.translate(droplet.id, on: page) else { return }
        Task { await translate([(droplet.id, text)]) }
    }

    private func wand(in size: CGSize, translates: Bool) {
        guard let panel = panel() else { return }

        Task {
            store.beginWand()

            let generation = store.generation
            let strokes: [[CGPoint]]
            do {
                #if DEBUG
                    try DemoMode.fault("wand-run")
                    try await DemoMode.park("wand-running")
                #endif

                strokes = try await found(in: panel)
            } catch {
                store.endWand()
                guard store.generation == generation, !translates || store.mode.isActive,
                    !Failure.isCancellation(error)
                else { return }
                AppLog.shared.log("wand failed - \(error)", level: .error, category: .translate)
                store.wandFailed = true
                return
            }

            let stale = store.generation != generation || (translates && !store.mode.isActive)
            let placed =
                strokes.isEmpty || stale
                ? [] : store.commit(strokes, on: page, in: size, translates: translates)

            store.endWand()

            await resolve(placed)
        }
    }

    private func resolve(_ droplet: Droplet) {
        Task { await resolve([droplet]) }
    }

    private func resolve(_ droplets: [Droplet]) async {
        let failures = AppLog.Failures()
        defer { failures.finish(category: .translate) }
        guard let panel = panel() else {
            for droplet in droplets {
                store.update(droplet.id, on: page, to: .failed(.notDrawable))
            }
            return
        }

        var read: [(id: Droplet.ID, text: String)] = []

        for droplet in droplets {
            guard !Task.isCancelled else { return }
            guard let text = await store.read(droplet, on: page, from: panel, failures: failures),
                droplet.translates
            else { continue }
            read.append((droplet.id, text))
        }

        await translate(read)
    }

    private func translate(_ read: [(id: Droplet.ID, text: String)]) async {
        guard !read.isEmpty else { return }

        guard
            let language = TranslationConfiguration.expected
                ?? TranslationStore.language(of: read.map(\.text).joined(separator: " "))
        else {
            AppLog.shared.log("no language recognised", level: .warning, category: .translate)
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
            AppLog.shared.log(
                "translation unavailable - language pack missing", level: .warning,
                category: .translate)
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
                    category: .translate
                )
                for entry in read {
                    store.update(entry.id, on: page, to: .failed(.untranslatable))
                }
                return
            }

            for (entry, text) in zip(read, translated) {
                store.update(entry.id, on: page, to: .done(text))
            }
        } catch let error as TranslationError {
            AppLog.shared.log(
                "\(engine.label) failed - \(error)", level: .error, category: .translate)
            for entry in read { store.update(entry.id, on: page, to: .failed(error)) }
        } catch {
            AppLog.shared.log(
                "\(engine.label) failed - \(error)", level: .error, category: .translate)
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
        let failures = AppLog.Failures()
        defer { failures.finish(category: .translate) }
        for (id, text) in store.pending(on: page) {
            do {
                let response = try await session.translate(text)
                store.update(id, on: page, to: .done(response.targetText))
            } catch {
                guard !Failure.isCancellation(error) else { return }
                failures.record("apple translation failed - \(error)", category: .translate)
                store.update(id, on: page, to: .failed(.untranslatable))
            }
        }
    }
}
