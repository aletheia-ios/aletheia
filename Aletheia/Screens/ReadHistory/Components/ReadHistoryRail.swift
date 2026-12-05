//
//  ReadHistoryRail.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/10/2026.
//

import SwiftUI

struct ReadHistoryRail: View {
    let days: [ReadHistoryViewModel.Day]
    let outlook: ReadHistoryViewModel.Outlook
    let since: Date?
    let totalCount: Int

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let node: CGFloat = 14
        static let nodeInset: CGFloat = 1
        static let nodeOffset: CGFloat = 3
        static let line: CGFloat = 2
        static let lineOpacity: Double = 0.6
        static let aheadOpacity: Double = 0.2
        static let dash: [CGFloat] = [3, 3]
        static let check: CGFloat = 8
        static let trackHeight: CGFloat = 4
        static let trackGap: CGFloat = 2
        static let fillOpacity: Double = 0.05
    }

    private enum Node {
        case filled
        case dotted
        case check
    }

    private enum Line {
        case read
        case ahead
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            SectionHeader("Sessions")

            VStack(alignment: .leading, spacing: 0) {
                Next

                ForEach(days) { day in
                    Stop(node: .filled, line: .read) {
                        DayEntry(day)
                    }
                }

                if let since {
                    Stop(node: .filled, line: nil) {
                        Caption(muted: false) {
                            Text("Started reading")
                        } detail: {
                            Text(since.formatted(date: .abbreviated, time: .omitted))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var Next: some View {
        switch outlook {
        case .estimate(let seconds, let left):
            Stop(node: .dotted, line: .ahead) {
                Caption(muted: true) {
                    Text("About \(ReadingFormat.duration(seconds)) to catch up")
                } detail: {
                    Text("^[\(left) chapter](inflect: true) left at your pace")
                }
            }
        case .needsChapter(let left):
            Stop(node: .dotted, line: .ahead) {
                Caption(muted: true) {
                    Text("Finish a chapter to estimate the rest")
                } detail: {
                    Text("^[\(left) chapter](inflect: true) left")
                }
            }
        case .caughtUp:
            Stop(node: .check, line: .read) {
                Caption(muted: false) {
                    Text("All caught up")
                } detail: {
                    Text("You've read every chapter out so far")
                }
            }
        case .unknown:
            EmptyView()
        }
    }

    private func DayEntry(_ day: ReadHistoryViewModel.Day) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(alignment: .firstTextBaseline) {
                Text(ReadingFormat.dayLabel(for: day.id))
                    .font(.headline)
                Spacer(minLength: dimensions.spacing.space8)
                Text(ReadingFormat.duration(day.seconds))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            ForEach(day.sessions) { session in
                Sitting(session)
            }
        }
    }

    private func Sitting(_ session: ReadHistoryViewModel.Session) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            HStack(alignment: .firstTextBaseline, spacing: dimensions.spacing.space8) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                    Title(session)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .fixedSize(horizontal: false, vertical: true)

                    Detail(session)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text(ReadingFormat.duration(session.seconds))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if totalCount > 0, let first = session.finished.first, let last = session.finished.last
            {
                Track(first: first, last: last)
            }
        }
        .padding(dimensions.spacing.space12)
        .background(
            .primary.opacity(Layout.fillOpacity),
            in: .rect(cornerRadius: dimensions.radius.radius12)
        )
    }

    @ViewBuilder
    private func Title(_ session: ReadHistoryViewModel.Session) -> some View {
        let numbers = session.finished

        if let first = numbers.first, let last = numbers.last {
            if numbers.count == 1 {
                Text("Chapter \(ReadingFormat.number(first))")
            } else if zip(numbers, numbers.dropFirst()).allSatisfy({ $1 - $0 == 1 }) {
                Text("Chapters \(ReadingFormat.number(first))-\(ReadingFormat.number(last))")
            } else {
                Text("Chapters \(numbers.map(ReadingFormat.number).formatted(.list(type: .and)))")
            }
        } else {
            Text("^[\(session.pages) page](inflect: true)")
        }
    }

    @ViewBuilder
    private func Detail(_ session: ReadHistoryViewModel.Session) -> some View {
        let time = session.startedDate.formatted(date: .omitted, time: .shortened)

        if session.finished.isEmpty {
            Text(time)
        } else {
            Text("\(time) · ^[\(session.pages) page](inflect: true)")
        }
    }

    private func Track(first: Double, last: Double) -> some View {
        let total = Double(totalCount)
        let start = min(max((first - 1) / total, 0), 1)
        let end = min(max(last / total, start), 1)

        return Canvas { context, size in
            let readWidth = max(size.width * start - Layout.trackGap, 0)
            let session = CGRect(
                x: size.width * start, y: 0,
                width: max(size.width * (end - start), size.height), height: size.height)

            context.fill(
                Capsule().path(in: CGRect(origin: .zero, size: size)), with: .style(.quaternary))
            if readWidth > 0 {
                let read = CGRect(x: 0, y: 0, width: readWidth, height: size.height)
                context.fill(Capsule().path(in: read), with: .style(.tertiary))
            }
            context.fill(Capsule().path(in: session), with: .color(Palette.brand))
        }
        .frame(height: Layout.trackHeight)
        .accessibilityHidden(true)
    }

    private func Caption(
        muted: Bool,
        @ViewBuilder title: () -> Text,
        @ViewBuilder detail: () -> Text
    ) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
            title()
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(muted ? HierarchicalShapeStyle.secondary : .primary)

            detail()
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func Stop(node: Node, line: Line?, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            VStack(spacing: 0) {
                NodeView(node)
                    .frame(width: Layout.node, height: Layout.node)
                    .padding(.top, Layout.nodeOffset)

                if let line {
                    Rectangle()
                        .fill(
                            line == .ahead
                                ? AnyShapeStyle(.primary.opacity(Layout.aheadOpacity))
                                : AnyShapeStyle(Palette.brand.opacity(Layout.lineOpacity))
                        )
                        .frame(width: Layout.line)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: Layout.node)
            .accessibilityHidden(true)

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, dimensions.spacing.space24)
        }
    }

    @ViewBuilder
    private func NodeView(_ node: Node) -> some View {
        switch node {
        case .filled:
            Circle()
                .fill(Palette.brand)
                .padding(Layout.nodeInset)
        case .dotted:
            Circle()
                .strokeBorder(
                    Palette.brand, style: StrokeStyle(lineWidth: Layout.line, dash: Layout.dash))
        case .check:
            Circle()
                .fill(Palette.success)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: Layout.check, weight: .heavy))
                        .foregroundStyle(.white)
                }
        }
    }
}
