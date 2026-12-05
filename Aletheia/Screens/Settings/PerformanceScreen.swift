//
//  PerformanceScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 20/10/2026.
//

import SwiftUI

struct PerformanceScreen: View {
    @Environment(\.dimensions) private var dimensions

    @State private var summaries: [PerformanceSummary]?
    @State private var archive: Archive?
    @State private var failure: Failure?

    private struct Archive: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private enum Layout {
        static let glyphWidth: CGFloat = 24
        static let screens: KeyValuePairs = [
            "Home Ready": "house", "Library Ready": "books.vertical", "Details Open": "doc.text",
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space32) {
                if let summaries, summaries.isEmpty {
                    UnavailableView(
                        "No Reports Yet", systemImage: "gauge.with.dots.needle.67percent"
                    ) {
                        Text(
                            "iOS sends a report about once a day while you use the app. The first one shows up here a day or two from now."
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, dimensions.spacing.space32)
                } else {
                    ForEach(summaries ?? []) { summary in
                        Version(summary)
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .navigationTitle("Performance")
        .navigationSubtitle("On-Device Metrics")
        .toolbar {
            if summaries?.isEmpty == false {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Share Reports", systemImage: "square.and.arrow.up", action: share)
                }
            }
        }
        .sheet(item: $archive) { BackupShareSheet(url: $0.url) }
        .alert(failure?.title ?? "", isPresented: failing, presenting: failure) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.sentence)
        }
        .task {
            #if DEBUG
                if DemoMode.holds("settings-performance-demo") {
                    summaries = [
                        PerformanceSummary(
                            version: "1.7.6", reports: 4, latest: .now, launch: .milliseconds(420),
                            frozen: .milliseconds(35), peakBytes: 310_000_000, hitchRatio: 2.4,
                            timings: [
                                "Home Ready": .milliseconds(380),
                                "Library Ready": .milliseconds(540),
                                "Details Open": .milliseconds(260),
                            ])
                    ]
                    return
                }
            #endif

            summaries = PerformanceSummary.byVersion(PerformanceReports.shared.reports())
        }
    }

    private var failing: Binding<Bool> {
        Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    }

    private func share() {
        do {
            #if DEBUG
                try DemoMode.fault("settings-performance")
            #endif

            archive = Archive(url: try PerformanceReports.shared.archive())
        } catch {
            failure = Failure(error, fallback: "Couldn't Share Reports")
        }
    }
}

extension PerformanceScreen {
    fileprivate typealias Row = (glyph: String, title: String, value: String)

    fileprivate func Version(_ summary: PerformanceSummary) -> some View {
        let app: [Row] = [
            summary.launch.map { ("bolt", "Launch", Self.format($0)) },
            summary.frozen.map { ("hourglass", "Frozen per Day", Self.format($0)) },
            summary.peakBytes.map {
                (
                    "memorychip", "Peak Memory",
                    ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory)
                )
            },
            summary.hitchRatio.map {
                (
                    "arrow.up.and.down", "Scroll Stutter",
                    "\($0.formatted(.number.precision(.fractionLength(1)))) ms/s"
                )
            },
        ].compactMap { $0 }
        let screens: [Row] = Layout.screens.compactMap { name, glyph in
            summary.timings[name].map { (glyph, name, Self.format($0)) }
        }

        return VStack(alignment: .leading, spacing: dimensions.spacing.space16) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                SectionHeader(summary.version)

                Text(
                    "^[\(summary.reports) report](inflect: true) · latest \(summary.latest.formatted(date: .abbreviated, time: .omitted))"
                )
                .font(.footnote)
                .foregroundStyle(.muted)
            }

            if !app.isEmpty { MetricGroup("App", app) }
            if !screens.isEmpty { MetricGroup("Screens", screens) }
        }
    }

    fileprivate func MetricGroup(_ title: String, _ rows: [Row]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text(title)
                .font(.footnote)
                .fontWeight(.semibold)
                .foregroundStyle(.muted)

            VStack(spacing: dimensions.spacing.space12) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider() }
                    Metric(row)
                }
            }
            .padding(dimensions.spacing.space16)
            .background(
                Palette.surface,
                in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous)
            )
        }
    }

    fileprivate func Metric(_ row: Row) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            Image(systemName: row.glyph)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: Layout.glyphWidth)

            Text(row.title)
                .font(.subheadline)

            Spacer(minLength: dimensions.spacing.space8)

            Text(row.value)
                .font(.subheadline.weight(.semibold))
                .fontDesign(.rounded)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    fileprivate static func format(_ duration: Duration) -> String {
        duration < .seconds(1)
            ? duration.formatted(.units(allowed: [.milliseconds], width: .abbreviated))
            : (duration / .seconds(1)).formatted(.number.precision(.fractionLength(1))) + " s"
    }
}
