//
//  InsightsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import Kingfisher
import SwiftUI

struct InsightsScreen: View {
    let series: DetailsComposer.Series
    let seriesId: SeriesRecord.ID

    @Environment(\.compositor) private var compositor
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @State private var vm: InsightsViewModel?
    @State private var index = 0

    #if DEBUG
    @State private var paused = DemoMode.holds("insights-paused")
    #else
    @State private var paused = false
    #endif

    @State private var elapsed: TimeInterval = 0
    @State private var resumed = Date.now
    @State private var pressed: Date?
    @State private var width: CGFloat = 0
    @GestureState private var holding = false

    private typealias Page = InsightsPage
    private typealias Tone = InsightsPage.Tone
    private typealias Line = InsightsPage.Line

    private struct Tick: Hashable {
        let index: Int
        let pages: Int
        let paused: Bool
    }

    private enum Layout {
        static let duration: TimeInterval = 5.5
        static let holdThreshold: TimeInterval = 0.22
        static let barHeight: CGFloat = 3
        static let barSpacing: CGFloat = 4
        static let trackOpacity: Double = 0.3
        static let barMargin: CGFloat = 20
        static let pageStrength = 0.55
        static let minute: TimeInterval = 60
        static let ticketMargin: CGFloat = 24
        static let ticketPadding: CGFloat = 22
        static let ticketRadius: CGFloat = 18
        static let ticketTilt: Double = -1.5
        static let ticketCoverWidth: CGFloat = 64
        static let ticketCoverHeight: CGFloat = 92
        static let ticketCoverSample = CGSize(width: ticketCoverWidth, height: ticketCoverHeight)
        static let ticketDash: [CGFloat] = [5, 4]
        static let darkInk = Color.black.opacity(0.88)

        static let fallback: [Tone] = [
            Tone(background: Color("appPurple"), ink: .white),
            Tone(background: Color("appOrange"), ink: darkInk),
            Tone(background: Color("appGreen"), ink: darkInk),
            Tone(background: Color("appPink"), ink: darkInk),
            Tone(background: Color("appBlue"), ink: .white),
            Tone(background: Color("appYellow"), ink: darkInk),
        ]
    }

    var body: some View {
        let pages = pages
        let tones = tones
        let current = pages.isEmpty ? nil : pages[min(index, pages.count - 1)]
        let onSummary = current?.kind == .summary

        ZStack {
            if let page = current {
                if onSummary {
                    Summary(pages)
                        .transition(.opacity)
                } else {
                    InsightsHalftone(
                        colors: [page.tone.background, tones[(page.id + 1) % tones.count].background],
                        seed: page.id,
                        strength: Layout.pageStrength
                    )
                    .ignoresSafeArea()
                    .id(page.id)
                    .transition(.opacity)

                    InsightsPageView(page: page, series: series, seriesId: seriesId, width: width)
                        .id(page.id)
                        .transition(.opacity)
                }
            } else {
                Palette.canvas.ignoresSafeArea()
                if let vm, let failure = vm.failure {
                    Unavailable(failure, vm: vm)
                }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: index)
        .contentShape(.rect)
        .gesture(Press(count: pages.count), isEnabled: current != nil && !onSummary)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: holding) { _, holding in
            if holding {
                pressed = .now
                pause()
            } else {
                resume()
            }
        }
        .safeAreaInset(edge: .top) {
            if current != nil, !onSummary {
                Bars(count: pages.count)
                    .padding(.horizontal, Layout.barMargin)
                    .padding(.vertical, 8)
            }
        }
        .toolbar {
            if current != nil, !onSummary {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") { skip(count: pages.count) }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .sensoryFeedback(.selection, trigger: index)
        .task(id: Tick(index: index, pages: pages.count, paused: paused || voiceOver || onSummary)) {
            guard !paused, !voiceOver, !onSummary, !pages.isEmpty else { return }
            try? await Task.sleep(for: .seconds(max(Layout.duration - elapsed, 0)))
            guard !Task.isCancelled else { return }
            advance(count: pages.count)
        }
        .task {
            let model =
                vm ?? InsightsViewModel(database: compositor.database, assets: compositor.assets, seriesId: seriesId)
            vm = model
            async let palette: Void = model.palette(
                cover: series.cover, modifier: AnyModifier.cover(series.source, referer: series.referer))
            await model.load()
            restartClock()
            await palette
        }
        .endsInterval(.insightsOpen, when: vm?.snapshot != nil || vm?.failure != nil)
        .accessibilityAction(named: "Next") { advance(count: pages.count) }
        .accessibilityAction(named: "Previous") { retreat() }
    }

    private func Unavailable(_ failure: Failure, vm: InsightsViewModel) -> some View {
        UnavailableView(failure.title, systemImage: "exclamationmark.triangle") {
            Text(failure.message)
        } actions: {
            if failure.isRetryable {
                Button("Try Again") {
                    Task {
                        await vm.load()
                        restartClock()
                    }
                }
                .buttonStyle(.glassProminent)
            }
        }
    }

    private func Summary(_ pages: [Page]) -> some View {
        SummaryScroll(colors: tones.map(\.background)) {
            VStack(spacing: 18) {
                Ticket(pages.compactMap(\.line))

                Button {
                    restart()
                } label: {
                    Label("Watch Again", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
            .padding(.horizontal, Layout.ticketMargin)
            .padding(.vertical, 16)
        }
    }

    private func Ticket(_ lines: [Line]) -> some View {
        let accent = tones.first { $0.ink == .white }?.background ?? InsightsPaper.printed

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                CoverImage(
                    url: series.cover, referer: series.referer, slug: series.sourceSlug,
                    decode: .fill(Layout.ticketCoverSample)
                )
                .frame(width: Layout.ticketCoverWidth, height: Layout.ticketCoverHeight)
                .clipShape(.rect(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Your Story")
                        .textCase(.uppercase)
                        .fontWeight(.heavy)
                        .foregroundStyle(accent)
                    Text(series.title)
                        .font(.system(.caption, design: .monospaced))
                        .fontWeight(.semibold)
                }
            }

            Dashes()

            ForEach(lines.indices, id: \.self) { index in
                TicketLine(lines[index], total: false)
            }

            if let snapshot = vm?.snapshot, snapshot.seconds > 0 {
                Dashes()
                TicketLine(
                    Line(
                        label: Text("Time Read"),
                        value: ReadingFormat.duration(snapshot.seconds),
                        detail: Text("across ^[\(snapshot.sessions) session](inflect: true)")
                    ),
                    total: true
                )
            }
        }
        .font(.system(.footnote, design: .monospaced))
        .foregroundStyle(InsightsPaper.printed)
        .padding(Layout.ticketPadding)
        .background(InsightsPaper.paper, in: .rect(cornerRadius: Layout.ticketRadius))
        .rotationEffect(.degrees(Layout.ticketTilt))
        .shadow(color: .black.opacity(0.45), radius: 24, y: 14)
    }

    private func TicketLine(_ line: Line, total: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                line.label
                    .textCase(.uppercase)
                    .fontWeight(.bold)
                line.detail
                    .font(.system(.caption2, design: .monospaced))
                    .opacity(0.6)
            }

            Spacer()

            Text(line.value)
                .textCase(.uppercase)
                .font(.system(total ? .title2 : .title3, design: .monospaced))
                .fontWeight(.heavy)
        }
        .accessibilityElement(children: .combine)
    }

    private func Dashes() -> some View {
        Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: width, y: 0))
        }
        .stroke(InsightsPaper.printed.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: Layout.ticketDash))
        .frame(height: 1)
        .clipped()
    }

    private func Bars(count: Int) -> some View {
        TimelineView(.animation(minimumInterval: nil, paused: paused || voiceOver)) { timeline in
            let running = paused || voiceOver ? elapsed : elapsed + timeline.date.timeIntervalSince(resumed)
            let progress = min(running / Layout.duration, 1)

            HStack(spacing: Layout.barSpacing) {
                ForEach(0..<(count - 1), id: \.self) { bar in
                    Capsule()
                        .fill(.white.opacity(Layout.trackOpacity))
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(.white)
                                    .frame(width: geo.size.width * (bar < index ? 1 : bar == index ? progress : 0))
                            }
                        }
                        .frame(height: Layout.barHeight)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func Press(count: Int) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($holding) { _, state, _ in state = true }
            .onEnded { value in
                let held = pressed.map { Date.now.timeIntervalSince($0) } ?? 0
                guard held < Layout.holdThreshold else { return }
                if value.location.x < width / 3 {
                    retreat()
                } else {
                    advance(count: count)
                }
            }
    }

    private func pause() {
        guard !paused else { return }
        elapsed += Date.now.timeIntervalSince(resumed)
        paused = true
    }

    private func resume() {
        guard paused else { return }
        resumed = .now
        paused = false
    }

    private func advance(count: Int) {
        guard index < count - 1 else { return }
        index += 1
        restartClock()
    }

    private func retreat() {
        index = max(index - 1, 0)
        restartClock()
    }

    private func skip(count: Int) {
        index = max(count - 1, 0)
    }

    private func restart() {
        index = 0
        restartClock()
    }

    private func restartClock() {
        elapsed = 0
        resumed = .now

        #if DEBUG
        if DemoMode.holds("insights-paused") { elapsed = Layout.duration * 0.6 }
        #endif
    }

    private var tones: [Tone] {
        let swatches = vm?.swatches ?? []
        guard swatches.count >= 2 else { return Layout.fallback }
        return swatches.map { Tone(background: $0.color, ink: $0.prefersDarkText ? Layout.darkInk : .white) }
    }

    private var pages: [Page] {
        guard let snapshot = vm?.snapshot else { return [] }

        let tones = tones
        var pages: [Page] = []
        func add(
            _ kind: Page.Kind, _ lead: Text, _ big: Page.Big, _ tail: Text,
            line: Line? = nil, visual: Page.Visual? = nil
        ) {
            let tone = kind == .summary ? Tone(background: Palette.canvas, ink: .white) : tones[pages.count % tones.count]
            pages.append(
                Page(id: pages.count, kind: kind, tone: tone, lead: lead, big: big, tail: tail, line: line, visual: visual))
        }

        func timeline(
            _ first: (label: Text, date: Date), _ second: (label: Text, date: Date),
            precise: Bool, gap: (String) -> Text
        ) -> Page.Visual {
            let (start, end) = first.date <= second.date ? (first, second) : (second, first)
            let seconds = end.date.timeIntervalSince(start.date)
            return .timeline(
                Page.Timeline(
                    start: Page.Timeline.Mark(label: start.label, date: start.date),
                    end: Page.Timeline.Mark(label: end.label, date: end.date),
                    gap: seconds < Layout.minute ? Text("Right away") : gap(ReadingFormat.span(from: start.date, to: end.date)),
                    precise: precise))
        }

        add(.intro, Text("Your story with"), .text(series.title), Text("Tap to begin"))

        if let position = snapshot.position, let added = series.addedDate {
            add(
                .insight,
                Text("Back in \(added.formatted(.dateTime.month(.wide).year())), this became your"),
                .count(Double(position), { ReadingFormat.ordinal($0) }),
                Text("series - out of \(snapshot.librarySize) in your library."),
                line: Line(
                    label: Text("Added as"), value: ReadingFormat.ordinal(position),
                    detail: Text("of \(snapshot.librarySize) series")),
                visual: .rows(snapshot.added))
        }

        if let first = series.firstReadDate {
            if let added = series.addedDate, Calendar.current.isDate(first, inSameDayAs: added) {
                let day = String(localized: "Day one")
                add(
                    .insight, Text("You couldn't wait."), .text(day),
                    Text("You started it the same day you added it."),
                    line: Line(label: Text("Started"), value: day, detail: Text("the day you added it")),
                    visual: timeline(
                        (Text("Added"), added), (Text("First read"), first), precise: true,
                        gap: { Text("\($0) later") }))
            } else if let added = series.addedDate, first > added {
                let span = ReadingFormat.span(from: added, to: first)
                add(
                    .insight, Text("You took your time."), .text(span),
                    Text("between adding it and starting."),
                    line: Line(label: Text("Started"), value: span, detail: Text("after adding it")),
                    visual: timeline(
                        (Text("Added"), added), (Text("First read"), first), precise: false,
                        gap: { Text("\($0) later") }))
            } else {
                let month = first.formatted(.dateTime.month(.wide).year())
                add(
                    .insight, Text("It all started in"), .text(month),
                    Text("when you first opened it."),
                    line: Line(
                        label: Text("Started"), value: first.formatted(.dateTime.month(.abbreviated).year()),
                        detail: Text("first opened")),
                    visual: series.addedDate.map { added in
                        timeline(
                            (Text("First read"), first), (Text("Added"), added), precise: false,
                            gap: { Text("\($0) later") })
                    })
            }
        }

        if let first = series.firstReadDate, let finished = series.finishedDate {
            let span = ReadingFormat.span(from: first, to: finished)
            add(
                .insight, Text("And then you finished it."), .text(span),
                Text("from your first chapter to the last."),
                line: Line(label: Text("Finished in"), value: span, detail: Text("first chapter to last")),
                visual: timeline(
                    (Text("First read"), first), (Text("Finished"), finished), precise: false,
                    gap: { Text($0) }))
        }

        if let busiest = snapshot.busiest {
            add(
                .insight,
                Text("On \(busiest.date.formatted(.dateTime.day().month(.wide))), you went all in."),
                .count(Double(busiest.chapters), { "\($0)" }),
                Text("chapters in a single day. Your usual is \(busiest.usual)."),
                line: Line(
                    label: Text("Busiest day"), value: "\(busiest.chapters)",
                    detail: Text("chapters on \(busiest.date.formatted(.dateTime.day().month(.abbreviated)))")))
        }

        if let gap = snapshot.gap {
            let span = ReadingFormat.span(from: gap.start, to: gap.end)
            let range = (gap.start..<gap.end).formatted(.interval.month(.abbreviated).day())
            add(
                .insight, Text("Then life happened."), .text(span),
                Text("away (\(range)). But you came back."),
                line: Line(label: Text("Longest break"), value: span, detail: Text(range)),
                visual: timeline(
                    (Text("Last read"), gap.start), (Text("Back"), gap.end), precise: false,
                    gap: { Text("\($0) away") }))
        }

        if let habit = snapshot.habit {
            let percent = Int((habit.share * 100).rounded())
            let (lead, tail, label, detail): (Text, Text, Text, Text) =
                switch habit.window {
                case .morning:
                    (
                        Text("An early riser."), Text("of your reading here happens in the morning."),
                        Text("Early riser"), Text("read in the morning")
                    )
                case .afternoon:
                    (
                        Text("An afternoon habit."), Text("of your reading here happens in the afternoon."),
                        Text("Afternoon reader"), Text("read in the afternoon")
                    )
                case .evening:
                    (
                        Text("An evening ritual."), Text("of your reading here happens in the evening."),
                        Text("Evening reader"), Text("read in the evening")
                    )
                case .night:
                    (
                        Text("A creature of the night."), Text("of your reading here happens at night."),
                        Text("Night owl"), Text("read at night")
                    )
                }
            add(
                .insight, lead, .count(Double(percent), { "\($0)%" }), tail,
                line: Line(label: label, value: "\(percent)%", detail: detail),
                visual: .ruler(hours: habit.hours, window: habit.window))
        }

        if let rank = snapshot.rank {
            add(
                .insight, Text("In your library, this one's a favourite."),
                .count(Double(rank), { ReadingFormat.ordinal($0) }),
                snapshot.beats.map { Text("most-read. More time than \($0)% of your series.") }
                    ?? Text("most-read in your library."),
                line: Line(
                    label: Text("Most-read"), value: ReadingFormat.ordinal(rank),
                    detail: snapshot.beats.map { Text("more than \($0)% of your series") } ?? Text("in your library")),
                visual: .rows(snapshot.read))
        }

        if series.rereads > 0 {
            add(
                .insight, Text("Some chapters hit different."),
                .count(Double(series.rereads), { "\($0)" }),
                series.rereads == 1
                    ? Text("chapter you came back to and read again.")
                    : Text("chapters you came back to and read again."),
                line: Line(
                    label: Text("Read again"), value: "\(series.rereads)",
                    detail: series.rereads == 1 ? Text("chapter") : Text("chapters")))
        }

        add(.summary, Text("Insights"), .text(""), Text(""))
        return pages
    }
}

private struct SummaryScroll<Content: View>: View {
    let colors: [Color]
    @ViewBuilder let content: Content

    @State private var scroll: CGFloat = 0

    var body: some View {
        ScrollView { content }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
                scroll = offset
            }
            .foregroundStyle(.white)
            .background {
                InsightsHalftone(colors: colors, offset: scroll)
                    .ignoresSafeArea()
            }
    }
}
