//
//  TrackerRestoreSavedSummary.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import SwiftUI

struct TrackerRestoreSavedSummary: View {
    let entry: TrackerImportEntry
    let tracker: Tracker

    @Environment(\.dimensions) private var dimensions

    var body: some View {
        let status = Status(raw: entry.remoteStatus, for: tracker) ?? .planning

        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Badge(text: status.label, tone: status.tone, size: .compact)

            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                if let total = entry.totalChapters, total > 0 {
                    ProgressView(value: Double(entry.progress), total: Double(total))
                        .tint(.brand)
                }

                ProgressText
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var ProgressText: some View {
        if let total = entry.totalChapters, total > 0 {
            Text("\(entry.progress) of \(total)")
        } else {
            Text("^[\(entry.progress) chapter](inflect: true) read")
        }
    }
}
