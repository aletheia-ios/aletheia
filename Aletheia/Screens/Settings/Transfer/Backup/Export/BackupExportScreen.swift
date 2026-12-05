//
//  BackupExportScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct BackupExportScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var phase: Phase
    @State private var summary: LibraryBackupSummary?
    @State private var lastBackupDate: Date?
    @State private var showingExporter = false
    @State private var showingTerms = false
    @Namespace private var glass

    enum Phase: Equatable {
        case idle
        case exporting
        case ready(URL)
        case failed(String)
    }

    init(phase: Phase = .idle, summary: LibraryBackupSummary? = nil, lastBackupDate: Date? = nil) {
        _phase = State(initialValue: phase)
        _summary = State(initialValue: summary)
        _lastBackupDate = State(initialValue: lastBackupDate)
    }

    private var isReady: Bool {
        if case .ready = phase { true } else { false }
    }

    var body: some View {
        ZStack {
            if case .failed(let reason) = phase {
                Failed(reason)
                    .transition(.opacity)
            } else {
                Content
                    .transition(.opacity)
            }
        }
        .animation(.settle, value: phase)
        .navigationTitle("Create Backup")
        .sensoryFeedback(.success, trigger: isReady) { _, ready in ready }
        .task {
            guard summary == nil else { return }
            summary = try? await LibraryBackupBuilder.summary(database: compositor.database)
        }
        .task {
            lastBackupDate =
                UserDefaults.standard.object(
                    forKey: Preferences.Key.libraryBackupExportedDate
                ) as? Date
        }
        .sheet(isPresented: $showingTerms) {
            BackupTermsSheet { Task { await export() } }
        }
        .sheet(isPresented: $showingExporter) {
            if let exportedFile {
                BackupShareSheet(url: exportedFile)
            }
        }
    }

    private var exportedFile: URL? {
        if case .ready(let url) = phase { url } else { nil }
    }

    private var Content: some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space24) {
                GlassEffectContainer(spacing: dimensions.spacing.space16) {
                    HStack(spacing: dimensions.spacing.space16) {
                        BackupPhaseIcon(
                            systemImage: iconName,
                            tint: iconTint,
                            tintOpacity: isReady ? 0.18 : 0.15,
                            isSpinning: phase == .exporting,
                            bounceTrigger: isReady,
                            namespace: glass
                        )

                        VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                            Text(title)
                                .font(.headline)
                            Text(description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(dimensions.spacing.space16)
                    .glassEffect(
                        .regular,
                        in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
                }

                LastBackupRow

                LibraryBackupManifestGroup(
                    title: "Library",
                    rows: [
                        ("book.closed", "Series", summary?.seriesCount),
                        ("square.stack", "Chapters", summary?.chapterCount),
                    ]
                )

                LibraryBackupManifestGroup(
                    title: "Organisation",
                    rows: [
                        ("tag", "Tags", summary?.tagCount),
                        ("person", "Authors", summary?.authorCount),
                        ("folder", "Collections", summary?.collectionCount),
                        ("link", "Tracker Links", summary?.trackerLinkCount),
                    ]
                )

                LibraryBackupManifestGroup(
                    title: "History",
                    rows: [
                        (
                            "clock.arrow.trianglehead.counterclockwise.rotate.90",
                            "Reading Sessions",
                            summary?.sessionCount
                        )
                    ]
                )

                Text(
                    "Covers and downloads aren't included. They get fetched again from your sources on restore."
                )
                .font(.caption)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, dimensions.spacing.space8)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
        }
        .safeAreaInset(edge: .bottom) {
            Action
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space8)
        }
    }

    private var iconName: String? {
        switch phase {
        case .idle: "shippingbox"
        case .exporting: "progress.indicator"
        case .ready: "checkmark.circle.fill"
        case .failed: nil
        }
    }

    private var iconTint: Color {
        switch phase {
        case .idle, .exporting: .brand
        case .ready: .success
        case .failed: .secondary
        }
    }

    private var title: String {
        switch phase {
        case .idle: "Back Up Your Library"
        case .exporting: "Exporting"
        case .ready: "Backup Ready"
        case .failed: ""
        }
    }

    private var description: String {
        switch phase {
        case .idle:
            "All of this goes into one file you can restore later."
        case .exporting:
            "Reading your library."
        case .ready(let url):
            "Save this \(byteCount(url)) file somewhere safe, like iCloud Drive or Files."
        case .failed:
            ""
        }
    }

    private func byteCount(_ url: URL) -> String {
        let size =
            (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private var LastBackupRow: some View {
        HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: "clock")
                .font(.caption)
                .foregroundStyle(.secondary)

            Group {
                if let lastBackupDate {
                    HStack(spacing: dimensions.spacing.space4) {
                        Text("Last backed up")
                        LiveRelativeText(date: lastBackupDate)
                    }
                } else {
                    Text("You haven't backed up before")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var Action: some View {
        switch phase {
        case .idle:
            ActionSlab(icon: "square.and.arrow.up.on.square", label: "Export Library") {
                showingTerms = true
            }
            .transition(.opacity)

        case .exporting:
            ActionSlab(icon: nil, label: "Exporting", tinted: false, isLoading: true) {}
                .transition(.opacity)

        case .ready:
            ActionSlab(icon: "square.and.arrow.down", label: "Save Backup") {
                showingExporter = true
            }
            .transition(.opacity)

        case .failed:
            EmptyView()
        }
    }

    private func Failed(_ reason: String) -> some View {
        UnavailableView("Couldn't Export", systemImage: "exclamationmark.triangle") {
            Text(reason)
        } actions: {
            Button("Try Again") { Task { await export() } }
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
    }

    private func export() async {
        phase = .exporting

        do {
            #if DEBUG
                try DemoMode.fault("settings-backup-export")
                try await DemoMode.park("settings-backup-exporting")
            #endif

            let backup = try await LibraryBackupBuilder.build(database: compositor.database)
            let data = try await LibraryBackupCodec.encodeOffMain(backup)
            let stamp = Date.now.formatted(.iso8601.year().month().day())

            let url = FileManager.default.temporaryDirectory
                .appending(path: "aletheia-backup-\(stamp).althbackup")
            try data.write(to: url, options: .atomic)

            phase = .ready(url)
            showingExporter = true

            let now = Date.now
            UserDefaults.standard.set(now, forKey: Preferences.Key.libraryBackupExportedDate)
            lastBackupDate = now
        } catch {
            AppLog.shared.log("backup export failed - \(error)", category: .backup)
            phase = .failed(
                Failure(error, fallback: "Something went wrong while building the backup.").sentence
            )
        }
    }
}
