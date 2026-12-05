//
//  WandUnavailableSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct WandUnavailableSheet: View {
    enum Reason: Hashable, Identifiable {
        case missing
        case downloading
        case preparing
        case failed(String)

        var id: Self { self }

        @MainActor
        init?(_ detector: Compositor.Detector) {
            #if DEBUG
                if DemoMode.holds("wand-downloading") {
                    self = .downloading
                    return
                }

                if DemoMode.holds("wand-missing") {
                    self = .missing
                    return
                }

                if DemoMode.holds("wand-preparing") {
                    self = .preparing
                    return
                }

                if DemoMode.faults("wand-unavailable") {
                    self = .failed(
                        "Couldn't prepare the Panel Detector. Try again, or remove it and download it again."
                    )
                    return
                }

                if DemoMode.holds("wand-running") { return nil }

                if DemoMode.faults("wand-run") { return nil }
            #endif

            switch detector.phase {
            case .ready: return nil
            case .missing: self = .missing
            case .downloading: self = .downloading
            case .preparing: self = .preparing
            case .failed: self = .failed(detector.errorMessage ?? "")
            }
        }
    }

    let reason: Reason

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            UnavailableView(title, systemImage: systemImage) {
                Text(description)
            }
            .toolbarTitleDisplayMode(.inline)
            .containerBackground(.clear, for: .navigation)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .dark)
    }

    private var title: String {
        switch reason {
        case .missing: "Panel Detector Needed"
        case .downloading: "Panel Detector Downloading"
        case .preparing: "Panel Detector Loading"
        case .failed: "Panel Detector Unavailable"
        }
    }

    private var systemImage: String {
        switch reason {
        case .missing, .preparing: "wand.and.sparkles"
        case .downloading: "arrow.down.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var description: String {
        switch reason {
        case .missing:
            "The wand and Find Text need a one-off download to find speech bubbles. Get it in Settings > Translations, under Wand. You can still draw around bubbles by hand."
        case .downloading:
            "The wand and Find Text are available once the download finishes. Settings > Translations shows how much is left."
        case .preparing:
            "The wand and Find Text are available once the Panel Detector has loaded."
        case .failed(let message):
            "\(message) Fix it in Settings > Translations, under Wand."
        }
    }
}
