//
//  WeeklyWrappedStory.swift
//  Aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct WeeklyWrappedStory: View {
    let wrapped: WeeklyWrapped
    let onFinish: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dimensions) private var dimensions
    @State private var index = 0

    #if DEBUG
    @State private var paused = DemoMode.holds("wrapped-paused")
    #else
    @State private var paused = false
    #endif

    @State private var elapsed: TimeInterval = 0
    @State private var resumed = Date.now
    @State private var pressed: Date?
    @State private var width: CGFloat = 0
    @GestureState private var holding = false

    fileprivate enum Page: Hashable {
        case week, themes, status, rhythm, recap
    }

    private struct Tick: Hashable {
        let index: Int
        let paused: Bool
    }

    private enum Layout {
        static let duration: TimeInterval = 11
        static let pop = Animation.spring(duration: 0.45, bounce: 0.4)
        static let activeBar: CGFloat = 1.6
        static let holdThreshold: TimeInterval = 0.22
        static let swap: TimeInterval = 0.35
        static let barHeight: CGFloat = 3
        static let barSpacing: CGFloat = 4
        static let trackOpacity = 0.3
        static let strength = 0.55
        static let backZone: CGFloat = 1.0 / 3
        static let tones: [Color] = [Color("appPurple"), Color("appOrange"), Color("appGreen"), Color("appBlue")]
    }

    private var pages: [Page] {
        [.week]
            + (wrapped.themes == nil ? [] : [.themes])
            + (wrapped.status == nil ? [] : [.status])
            + (wrapped.rhythm == nil ? [] : [.rhythm])
            + [.recap]
    }

    var body: some View {
        let pages = pages
        let page = pages[min(index, pages.count - 1)]
        let story = page != .recap

        ZStack {
            Color.black
                .ignoresSafeArea()

            if story {
                InsightsHalftone(
                    colors: [
                        Layout.tones[index % Layout.tones.count], Layout.tones[(index + 1) % Layout.tones.count],
                    ],
                    seed: index, strength: Layout.strength
                )
                .ignoresSafeArea()
                .id(index)
                .transition(.opacity)

                WrappedPage(page: page, wrapped: wrapped, width: width)
                    .id(page)
                    .transition(.opacity)
            } else {
                WrappedRecap(wrapped: wrapped, onFinish: onFinish) { restart() }
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: Layout.swap), value: index)
        .contentShape(.rect)
        .gesture(Press(count: pages.count), isEnabled: story)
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
            if story {
                VStack(alignment: .trailing, spacing: dimensions.spacing.space8) {
                    Bars(count: pages.count - 1)
                    Button("Skip") { index = pages.count - 1 }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, dimensions.spacing.space20)
                .padding(.top, dimensions.spacing.space8)
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .task(id: Tick(index: index, paused: paused || voiceOver || !story)) {
            guard !paused, !voiceOver, story else { return }
            try? await Task.sleep(for: .seconds(max(Layout.duration - elapsed, 0)))
            guard !Task.isCancelled else { return }
            advance(count: pages.count)
        }
        .accessibilityAction(named: "Next") { advance(count: pages.count) }
        .accessibilityAction(named: "Previous") { retreat() }
    }

    private func Press(count: Int) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($holding) { _, state, _ in state = true }
            .onEnded { value in
                let held = pressed.map { Date.now.timeIntervalSince($0) } ?? 0
                guard held < Layout.holdThreshold else { return }
                if value.location.x < width * Layout.backZone {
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

    private func restart() {
        index = 0
        restartClock()
    }

    private func restartClock() {
        elapsed = 0
        resumed = .now
    }

    private func Bars(count: Int) -> some View {
        TimelineView(.animation(minimumInterval: nil, paused: paused || voiceOver)) { timeline in
            let running = paused || voiceOver ? elapsed : elapsed + timeline.date.timeIntervalSince(resumed)
            let progress = min(running / Layout.duration, 1)

            HStack(spacing: Layout.barSpacing) {
                ForEach(0..<count, id: \.self) { bar in
                    Capsule()
                        .fill(.white.opacity(Layout.trackOpacity))
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(.white)
                                    .frame(width: geo.size.width * (bar < index ? 1 : bar == index ? progress : 0))
                                    .animation(Layout.pop, value: index)
                            }
                        }
                        .frame(height: Layout.barHeight)
                        .scaleEffect(y: bar == index ? Layout.activeBar : 1)
                        .animation(Layout.pop, value: index)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct WrappedPage: View {
    let page: WeeklyWrappedStory.Page
    let wrapped: WeeklyWrapped
    let width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dimensions) private var dimensions
    @State private var shown = false

    private enum Layout {
        static let margin: CGFloat = 28
        static let bigSize: CGFloat = 104
        static let bigScale: CGFloat = 0.35
        static let termSize: CGFloat = 52
        static let termScale: CGFloat = 0.4
        static let popFrom: CGFloat = 0.85
        static let countFrom: CGFloat = 0.6
        static let pop = Animation.spring(duration: 0.55, bounce: 0.45)
        static let count: TimeInterval = 1.1
        static let wave: TimeInterval = 1.3
        static let leadDelay: Double = 0.05
        static let bigDelay: Double = 0.3
        static let tailDelay: Double = 0.65
        static let visualDelay: Double = 0.85
        static let percent = 100.0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            Spacer()

            Lead
                .font(.title2)
                .fontWeight(.bold)
                .modifier(Rise(shown: shown, delay: Layout.leadDelay))

            Headline

            Tail
                .font(.title3)
                .fontWeight(.semibold)
                .modifier(Rise(shown: shown, delay: Layout.tailDelay))

            Visual
                .padding(.top, dimensions.spacing.space12)

            Spacer()
            Spacer()
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Layout.margin)
        .accessibilityElement(children: .combine)
        .onAppear { shown = true }
    }

    private var chartWidth: CGFloat { max(width - Layout.margin * 2, 0) }

    @ViewBuilder
    private var Lead: some View {
        switch page {
        case .week: Text("Your week in reading")
        case .themes: Text("This week you've been into")
        case .status:
            (wrapped.status?.ongoing ?? 0) >= 0.5 ? Text("You chase the new stuff") : Text("You finish what you start")
        case .rhythm: Text(Wording.title(wrapped.rhythm?.daypart ?? .night))
        case .recap: EmptyView()
        }
    }

    @ViewBuilder
    private var Headline: some View {
        switch page {
        case .week:
            Count(Double(wrapped.week.chapters)) { "\($0)" }
        case .themes:
            if let top = wrapped.themes?.top.first {
                Text(verbatim: "\u{300C}\(Wording.name(top))\u{300D}")
                    .font(.system(size: Layout.termSize, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(Layout.termScale)
                    .textRenderer(InsightsReveal(progress: shown ? 1 : 0, motion: !reduceMotion))
                    .animation(.easeOut(duration: Layout.wave).delay(Layout.bigDelay), value: shown)
                    .scaleEffect(shown ? 1 : Layout.popFrom, anchor: .leading)
                    .animation(Layout.pop.delay(Layout.bigDelay), value: shown)
            }
        case .status:
            let ongoing = wrapped.status?.ongoing ?? 0
            Count(max(ongoing, 1 - ongoing) * Layout.percent) { "\($0)%" }
        case .rhythm:
            Count((wrapped.rhythm?.share ?? 0) * Layout.percent) { "\($0)%" }
        case .recap:
            EmptyView()
        }
    }

    @ViewBuilder
    private var Tail: some View {
        switch page {
        case .week:
            wrapped.week.chapters == 1
                ? Text("chapter across ^[\(wrapped.week.series) series](inflect: true) in the last 7 days")
                : Text("chapters across ^[\(wrapped.week.series) series](inflect: true) in the last 7 days")
        case .themes:
            let rest = (wrapped.themes?.top.dropFirst() ?? []).map(Wording.name)
            if rest.count == 2 {
                Text("with \(rest[0]) and \(rest[1]) close behind")
            } else if let next = rest.first {
                Text("with \(next) close behind")
            }
        case .status:
            (wrapped.status?.ongoing ?? 0) >= 0.5
                ? Text("of this week's reading is still ongoing")
                : Text("of this week's reading is already completed")
        case .rhythm:
            Wording.when(wrapped.rhythm?.daypart ?? .night)
        case .recap:
            EmptyView()
        }
    }

    @ViewBuilder
    private var Visual: some View {
        switch page {
        case .week:
            DayChart(days: wrapped.week.days, width: chartWidth, shown: shown, delay: Layout.visualDelay)
        case .themes:
            if let themes = wrapped.themes {
                ThemeChart(themes: themes, width: chartWidth, shown: shown, delay: Layout.visualDelay)
            }
        case .status:
            if let status = wrapped.status {
                StatusChart(ongoing: status.ongoing, shown: shown, delay: Layout.visualDelay)
            }
        case .rhythm:
            if let rhythm = wrapped.rhythm {
                HourChart(rhythm: rhythm, width: chartWidth, shown: shown, delay: Layout.visualDelay)
            }
        case .recap:
            EmptyView()
        }
    }

    private func Count(_ value: Double, format: @escaping (Int) -> String) -> some View {
        CountingText(value: shown ? value : 0) { format(Int($0.rounded())) }
            .animation(.easeOut(duration: Layout.count).delay(Layout.bigDelay), value: shown)
            .font(.system(size: Layout.bigSize, weight: .black, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(Layout.bigScale)
            .scaleEffect(shown ? 1 : Layout.countFrom, anchor: .leading)
            .opacity(shown ? 1 : 0)
            .animation(Layout.pop.delay(Layout.bigDelay), value: shown)
    }
}

private enum Wording {
    static func name(_ theme: WeeklyWrapped.Theme) -> String {
        theme.blurred ? BrailleText.encode(theme.name) : theme.name
    }

    static func title(_ part: WeeklyWrapped.Daypart) -> LocalizedStringKey {
        switch part {
        case .morning: "Early bird"
        case .afternoon: "Afternoon reader"
        case .evening: "Evening reader"
        case .night: "Night owl"
        }
    }

    static func when(_ part: WeeklyWrapped.Daypart) -> Text {
        switch part {
        case .morning: Text("of your reading happens before noon")
        case .afternoon: Text("of your reading happens between noon and 5pm")
        case .evening: Text("of your reading happens between 5 and 10pm")
        case .night: Text("of your reading happens after 10pm")
        }
    }
}

private enum Chart {
    static let dim = 0.4
    static let track = 0.2
    static let stagger: Double = 0.06
    static let grow = Animation.spring(duration: 0.6, bounce: 0.4)
    static let pop = Animation.spring(duration: 0.5, bounce: 0.5)
    static let popFrom: CGFloat = 0.8
    static let week = 7

    static func weekday(slot: Int, of count: Int) -> Int {
        let today = Calendar.current.component(.weekday, from: .now) - 1
        return ((today - (count - 1 - slot)) % week + week) % week
    }
}

private struct DayChart: View {
    let days: [Int]
    let width: CGFloat
    let shown: Bool
    let delay: Double

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let height: CGFloat = 120
        static let floor: CGFloat = 4
    }

    var body: some View {
        let peak = max(days.max() ?? 0, 1)
        let symbols = Calendar.current.veryShortWeekdaySymbols

        HStack(alignment: .bottom, spacing: dimensions.spacing.space8) {
            ForEach(days.indices, id: \.self) { index in
                let last = index == days.count - 1
                let weekday = Chart.weekday(slot: index, of: days.count)

                VStack(spacing: dimensions.spacing.space4) {
                    Text(verbatim: days[index] > 0 ? "\(days[index])" : "")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .opacity(shown ? 1 : 0)

                    Capsule()
                        .fill(.white.opacity(last ? 1 : Chart.dim))
                        .frame(height: shown ? max(Layout.height * CGFloat(days[index]) / CGFloat(peak), Layout.floor) : Layout.floor)

                    Text(symbols[weekday])
                        .font(.caption)
                        .fontWeight(last ? .heavy : .semibold)
                        .opacity(last ? 1 : Chart.dim * 2)
                }
                .frame(maxWidth: .infinity)
                .animation(Chart.grow.delay(delay + Chart.stagger * Double(index)), value: shown)
            }
        }
        .frame(width: width, height: Layout.height + dimensions.spacing.space48, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

private struct ThemeChart: View {
    let themes: WeeklyWrapped.Themes
    let width: CGFloat
    let shown: Bool
    let delay: Double

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let bar: CGFloat = 10
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            ForEach(Array(themes.top.enumerated()), id: \.offset) { rank, theme in
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(Wording.name(theme))
                        .font(.headline)
                        .lineLimit(1)

                    Capsule()
                        .fill(.white.opacity(Chart.track))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(rank == 0 ? 1 : Chart.dim * 2))
                                .frame(width: shown ? width * theme.weight : 0)
                        }
                        .frame(width: width, height: Layout.bar)
                }
                .opacity(shown ? 1 : 0)
                .scaleEffect(shown ? 1 : Chart.popFrom, anchor: .leading)
                .animation(Chart.grow.delay(delay + Chart.stagger * 3 * Double(rank)), value: shown)
            }

            if let rising = themes.rising {
                Text("\u{2191} New this week: \(Wording.name(rising))")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .padding(.horizontal, dimensions.spacing.space12)
                    .padding(.vertical, dimensions.spacing.space8)
                    .background(.white.opacity(Chart.track), in: .capsule)
                    .padding(.top, dimensions.spacing.space8)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown ? 1 : Chart.popFrom, anchor: .leading)
                    .animation(Chart.pop.delay(delay + Chart.stagger * 10), value: shown)
            }
        }
    }
}

private struct StatusChart: View {
    let ongoing: Double
    let shown: Bool
    let delay: Double

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let size: CGFloat = 132
        static let line: CGFloat = 22
        static let top: Double = -90
        static let percent = 100.0
    }

    var body: some View {
        HStack(spacing: dimensions.spacing.space24) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(Chart.track), lineWidth: Layout.line)
                Circle()
                    .trim(from: 0, to: shown ? ongoing : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: Layout.line, lineCap: .round))
                    .rotationEffect(.degrees(Layout.top))
            }
            .frame(width: Layout.size, height: Layout.size)
            .scaleEffect(shown ? 1 : Chart.popFrom)
            .animation(Chart.grow.delay(delay), value: shown)

            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                Legend(Text("Ongoing"), share: ongoing, strong: true)
                Legend(Text("Completed"), share: 1 - ongoing, strong: false)
            }
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : Chart.popFrom, anchor: .leading)
            .animation(Chart.pop.delay(delay + Chart.stagger * 6), value: shown)
        }
        .accessibilityHidden(true)
    }

    private func Legend(_ label: Text, share: Double, strong: Bool) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Circle()
                .fill(.white.opacity(strong ? 1 : Chart.track * 2))
                .frame(width: dimensions.size.dot, height: dimensions.size.dot)
            label
                .font(.subheadline)
                .fontWeight(.semibold)
            Text(verbatim: "\(Int((share * Layout.percent).rounded()))%")
                .font(.subheadline)
                .fontWeight(.heavy)
                .monospacedDigit()
        }
    }
}

private struct HourChart: View {
    let rhythm: WeeklyWrapped.Rhythm
    let width: CGFloat
    let shown: Bool
    let delay: Double

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let gap: CGFloat = 2
        static let labelWidth: CGFloat = 16
        static let empty = 0.08
        static let floor = 0.25
        static let sweep: Double = 0.025
        static let marks = [0, 6, 12, 18]
    }

    var body: some View {
        let hours = rhythm.grid.first?.count ?? 0
        let peak = max(rhythm.grid.flatMap { $0 }.max() ?? 0, 1)
        let cell = max((width - Layout.labelWidth - Layout.gap * CGFloat(hours)) / CGFloat(max(hours, 1)), 1)
        let symbols = Calendar.current.veryShortWeekdaySymbols

        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            VStack(spacing: Layout.gap) {
                ForEach(rhythm.grid.indices, id: \.self) { day in
                    let weekday = Chart.weekday(slot: day, of: rhythm.grid.count)

                    HStack(spacing: Layout.gap) {
                        Text(symbols[weekday])
                            .font(.caption2)
                            .fontWeight(.bold)
                            .opacity(Chart.dim * 2)
                            .frame(width: Layout.labelWidth, alignment: .leading)

                        ForEach(0..<hours, id: \.self) { hour in
                            let value = rhythm.grid[day][hour]

                            RoundedRectangle(cornerRadius: dimensions.radius.radius4 / 2)
                                .fill(
                                    .white.opacity(
                                        value == 0
                                            ? Layout.empty
                                            : Layout.floor + (1 - Layout.floor) * Double(value) / Double(peak))
                                )
                                .frame(width: cell, height: cell)
                                .scaleEffect(shown ? 1 : 0.2)
                                .opacity(shown ? 1 : 0)
                                .animation(Chart.pop.delay(delay + Layout.sweep * Double(hour)), value: shown)
                        }
                    }
                }
            }

            HStack(spacing: 0) {
                ForEach(Layout.marks, id: \.self) { hour in
                    Text(Self.label(hour))
                        .font(.caption2)
                        .fontWeight(.bold)
                        .opacity(Chart.dim * 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, Layout.labelWidth + Layout.gap)

            if let busiest = rhythm.busiest {
                Text("Busiest day: \(Calendar.current.weekdaySymbols[busiest - 1])")
                    .font(.headline)
                    .padding(.top, dimensions.spacing.space8)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown ? 1 : Chart.popFrom, anchor: .leading)
                    .animation(Chart.pop.delay(delay + Chart.stagger * 12), value: shown)
            }
        }
        .frame(width: width, alignment: .leading)
    }

    private static func label(_ hour: Int) -> String {
        var components = DateComponents()
        components.hour = hour
        let date = Calendar.current.date(from: components) ?? .now
        return date.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)))
    }
}

private struct WrappedRecap: View {
    let wrapped: WeeklyWrapped
    let onFinish: () -> Void
    let onReplay: () -> Void

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let percent = 100.0
        static let shrink: CGFloat = 0.6
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text("Your Week")
                        .font(.largeTitle)
                        .fontWeight(.black)
                    Text("The last 7 days, in short.")
                        .font(.subheadline)
                        .foregroundStyle(.muted)
                }

                Grid(horizontalSpacing: dimensions.spacing.space12, verticalSpacing: dimensions.spacing.space12) {
                    GridRow {
                        Tile(Text("Chapters"), value: "\(wrapped.week.chapters)")
                        Tile(Text("Series"), value: "\(wrapped.week.series)")
                    }
                    GridRow {
                        if let theme = wrapped.themes?.top.first {
                            Tile(Text("Top Theme"), value: Wording.name(theme))
                        }
                        if let status = wrapped.status {
                            Tile(
                                Text("Still Ongoing"),
                                value: "\(Int((status.ongoing * Layout.percent).rounded()))%")
                        }
                    }
                    if let rhythm = wrapped.rhythm {
                        GridRow {
                            Tile(Text("Reading Time"), value: Wording.title(rhythm.daypart))
                                .gridCellColumns(2)
                        }
                    }
                }

                VStack(spacing: dimensions.spacing.space12) {
                    Button(action: onFinish) {
                        Text("See Your Picks")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)

                    Button(action: onReplay) {
                        Label("Watch Again", systemImage: "arrow.counterclockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .padding(dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space48)
        }
        .scrollIndicators(.hidden)
        .background(Palette.canvas)
    }

    private func Tile(_ label: Text, value: String) -> some View {
        Tile(label, value: Text(verbatim: value))
    }

    private func Tile(_ label: Text, value: LocalizedStringKey) -> some View {
        Tile(label, value: Text(value))
    }

    private func Tile(_ label: Text, value: Text) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
            label
                .font(.caption)
                .foregroundStyle(.muted)
            value
                .font(.title2)
                .fontWeight(.heavy)
                .lineLimit(1)
                .minimumScaleFactor(Layout.shrink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space16)
        .background(.surface, in: .rect(cornerRadius: dimensions.radius.radius12))
    }
}

private struct Rise: ViewModifier {
    let shown: Bool
    let delay: Double

    private enum Layout {
        static let rise: CGFloat = 24
        static let from: CGFloat = 0.92
        static let spring = Animation.spring(duration: 0.5, bounce: 0.4)
    }

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : Layout.rise)
            .scaleEffect(shown ? 1 : Layout.from, anchor: .leading)
            .animation(Layout.spring.delay(delay), value: shown)
    }
}
