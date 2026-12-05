//
//  BackupImportScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct BackupImportScreen: View {
    var onFinish: () -> Void
    private let file: URL?

    @State private var phase: Phase
    @State private var showingPicker: Bool
    @State private var confirmingWipe: LibraryBackup?
    @State private var showingReconnect = false
    @State private var pushes = 0
    @State private var confirmingDone = false
    @Namespace private var glass

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    enum Phase: Equatable {
        case idle
        case reading
        case ready(LibraryBackup, summary: LibraryBackupSummary)
        case restoring(summary: LibraryBackupSummary, done: Int, total: Int)
        case restored(LibraryBackupRestorer.Summary)
        case failed(String)
    }

    init(
        onFinish: @escaping () -> Void,
        file: URL? = nil,
        phase: Phase = .idle,
        picksFile: Bool = true
    ) {
        self.onFinish = onFinish
        self.file = file
        _phase = State(initialValue: phase)
        _showingPicker = State(initialValue: file == nil && picksFile && phase == .idle)
    }

    private var isReady: Bool {
        if case .ready = phase { true } else { false }
    }

    private var isRestoring: Bool {
        if case .restoring = phase { true } else { false }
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
        .navigationTitle("Restore Backup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close", systemImage: "xmark", action: onFinish)
                    .labelStyle(.iconOnly)
                    .disabled(isRestoring)
            }
        }
        .interactiveDismissDisabled(isRestoring)
        .sensoryFeedback(.success, trigger: isReady) { _, ready in ready }
        .task {
            guard let file, case .idle = phase else { return }
            await load(from: file)
        }
        .fileImporter(isPresented: $showingPicker, allowedContentTypes: [.aletheiaBackup, .data]) {
            result in
            switch result {
            case .success(let url): Task { await load(from: url) }
            case .failure: break
            }
        }
        .alert(
            "Wipe and Restore Library?",
            isPresented: Binding(
                get: { confirmingWipe != nil },
                set: { if !$0 { confirmingWipe = nil } }
            ),
            presenting: confirmingWipe
        ) { backup in
            Button("Cancel", role: .cancel) {}
            Button("Wipe and Restore", role: .destructive) {
                Task { await restore(backup) }
            }
        } message: { _ in
            Text(
                "This replaces your entire library with what's in this backup. Series and chapters not in the backup will be deleted. This can't be undone."
            )
        }
    }

    private var Content: some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space24) {
                if case .restoring(let summary, let done, let total) = phase {
                    Restoring(summary, done: done, total: total)
                        .transition(.opacity)
                } else {
                    Header
                }

                if case .ready(let backup, let summary) = phase {
                    ExportedRow(backup)
                    DriftBanner(backup)
                    Manifest(summary)
                    Text(
                        "Your library gets replaced with this backup. Series on installed sources reconnect, the rest stay disconnected until their source is installed."
                    )
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, dimensions.spacing.space8)
                }

                if case .restored(let summary) = phase {
                    LibraryBackupManifestGroup(
                        title: "Restored",
                        rows: [
                            ("checkmark.circle", "Connected", summary.restoredCount),
                            ("bolt.slash", "Disconnected", summary.disconnectedCount),
                        ]
                    )

                    if !summary.missingSources.isEmpty {
                        MissingSources(summary.missingSources)
                    }

                    if !summary.failures.isEmpty {
                        FailuresList(summary.failures)
                    }
                }
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.top, dimensions.spacing.space16)
        }
        .safeAreaInset(edge: .bottom) {
            Action
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space8)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingReconnect) {
            ReconnectListsScreen(missing: missingSources, onFinish: onFinish)
        }
        .alert("Sources Still Disconnected", isPresented: $confirmingDone) {
            Button("Reconnect Sources") {
                pushes += 1
                showingReconnect = true
            }
            Button("Leave for Now", role: .destructive, action: onFinish)
        } message: {
            Text(ReconnectViewModel.leaving(outstanding.count))
        }
    }

    private var missingSources: [LibraryBackup.SourceEntry] {
        if case .restored(let summary) = phase { summary.missingSources } else { [] }
    }

    private var outstanding: [LibraryBackup.SourceEntry] {
        missingSources.filter { compositor.registry.source(slug: $0.slug) == nil }
    }

    @ViewBuilder
    private func MissingSources(_ sources: [LibraryBackup.SourceEntry]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            SectionHeader("Sources to Install")

            Text(
                sources.count == 1
                    ? "This backup used 1 source that isn't installed here. Your series are restored and reconnect as soon as it is."
                    : "This backup used \(sources.count) sources that aren't installed here. Your series are restored and reconnect as soon as they are."
            )
            .font(.footnote)
            .foregroundStyle(.muted)

            ForEach(sources, id: \.slug) { source in
                HStack(spacing: dimensions.spacing.space8) {
                    Text(source.name)
                        .font(.caption)

                    if source.adult { AdultBadge() }

                    Spacer()

                    Text(source.listURL.isEmpty ? "Install manually" : origin(source.listURL))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

        }
        .padding(dimensions.spacing.space16)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
    }

    private func origin(_ listURL: String) -> String {
        URL(string: listURL)?.host() ?? listURL
    }

    private var Header: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space16) {
            HStack(spacing: dimensions.spacing.space16) {
                BackupPhaseIcon(
                    systemImage: iconName,
                    tint: iconTint,
                    tintOpacity: isReady ? 0.18 : 0.15,
                    isSpinning: phase == .reading,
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
    }

    private var iconName: String? {
        switch phase {
        case .idle: "tray.and.arrow.down"
        case .reading, .restoring: "progress.indicator"
        case .ready: "checkmark.circle.fill"
        case .restored: "checkmark.seal.fill"
        case .failed: nil
        }
    }

    private var iconTint: Color {
        switch phase {
        case .idle, .reading, .restoring: .brand
        case .ready, .restored: .success
        case .failed: .secondary
        }
    }

    private var title: String {
        switch phase {
        case .idle: "Restore from a Backup"
        case .reading: "Reading Backup"
        case .ready: "Backup Found"
        case .restoring: "Restoring Library"
        case .restored: "Library Restored"
        case .failed: ""
        }
    }

    private var description: String {
        switch phase {
        case .idle:
            "Pick a backup file to see what's in it."
        case .reading:
            "Opening the file."
        case .ready:
            "Review what's inside, then replace your library with it."
        case .restoring:
            "Writing everything back."
        case .restored:
            "Your library now matches this backup."
        case .failed:
            ""
        }
    }

    @ViewBuilder
    private func DriftBanner(_ backup: LibraryBackup) -> some View {
        switch drift(backup) {
        case .same:
            EmptyView()

        case .older(let written):
            Banner(
                title: written.isEmpty
                    ? Text("Written with an older version")
                    : Text("Written with version \(written)"),
                message: Text(
                    "Older data may not restore correctly. Anything backups started saving after that version isn't in this file, so those details won't come back."
                ),
                systemImage: "clock.arrow.circlepath",
                tone: .warning
            )

        case .newer(let written):
            Banner(
                title: Text("Written with version \(written)"),
                message: Text(
                    "Some newer data may not restore and anything this version doesn't know gets dropped. Update Aletheia first."
                ),
                systemImage: "exclamationmark.triangle.fill",
                tone: .danger
            )
        }
    }

    private enum Drift {
        case same
        case older(String)
        case newer(String)
    }

    private func drift(_ backup: LibraryBackup) -> Drift {
        let written = backup.exportedByAppVersion
        guard !written.isEmpty else { return .older("") }

        let current = Constants.App.version
        switch written.compare(current, options: .numeric) {
        case .orderedSame: return .same
        case .orderedAscending: return .older(written)
        case .orderedDescending: return .newer(written)
        }
    }

    private func ExportedRow(_ backup: LibraryBackup) -> some View {
        let written = backup.exportedByAppVersion
        let drifted = written != Constants.App.version

        return FlowLayout(spacing: dimensions.spacing.space8) {
            LiveRelative(date: Date(timeIntervalSince1970: TimeInterval(backup.exportedDate))) {
                Badge(text: $0, systemImage: "clock", tone: .neutral, size: .compact)
            }

            Badge(
                text: written.isEmpty ? "An older version" : written,
                systemImage: "shippingbox", tone: drifted ? .warning : .neutral, size: .compact)

            Badge(
                text: Constants.App.version, systemImage: "app.badge", tone: .neutral,
                size: .compact)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func Restoring(_ summary: LibraryBackupSummary, done: Int, total: Int) -> some View {
        let fraction = total > 0 ? Double(done) / Double(total) : 0

        return VStack(spacing: dimensions.spacing.space24) {
            BackupRestoreOrbit(done: done, total: total)
                .padding(.top, dimensions.spacing.space8)

            VStack(spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            LibraryBackupManifestGroup(
                title: "Written So Far",
                rows: [
                    ("book.closed", "Series", done),
                    ("square.stack", "Chapters", Int(Double(summary.chapterCount) * fraction)),
                ]
            )
        }
    }

    private func Manifest(_ summary: LibraryBackupSummary) -> some View {
        VStack(spacing: dimensions.spacing.space24) {
            LibraryBackupManifestGroup(
                title: "Library",
                rows: [
                    ("book.closed", "Series", summary.seriesCount),
                    ("square.stack", "Chapters", summary.chapterCount),
                ]
            )

            LibraryBackupManifestGroup(
                title: "Organisation",
                rows: [
                    ("tag", "Tags", summary.tagCount),
                    ("person", "Authors", summary.authorCount),
                    ("folder", "Collections", summary.collectionCount),
                    ("link", "Tracker Links", summary.trackerLinkCount),
                ]
            )

            LibraryBackupManifestGroup(
                title: "History",
                rows: [
                    (
                        "clock.arrow.trianglehead.counterclockwise.rotate.90",
                        "Reading Sessions", summary.sessionCount
                    )
                ]
            )
        }
    }

    @ViewBuilder
    private var Action: some View {
        switch phase {
        case .idle:
            ActionSlab(icon: "doc.badge.plus", label: "Choose File") {
                showingPicker = true
            }
            .transition(.opacity)

        case .reading:
            ActionSlab(icon: nil, label: "Reading", tinted: false, isLoading: true) {}
                .transition(.opacity)

        case .ready(let backup, _):
            ActionSlab(icon: "arrow.triangle.2.circlepath", label: "Restore Library") {
                confirmingWipe = backup
            }
            .transition(.opacity)

        case .restoring:
            ActionSlab(icon: nil, label: "Restoring", tinted: false, isLoading: true) {}
                .transition(.opacity)

        case .restored(let summary) where summary.missingSources.isEmpty:
            ActionSlab(icon: "xmark", label: "Close", action: onFinish)
                .transition(.opacity)

        case .restored:
            VStack(spacing: dimensions.spacing.space12) {
                ActionSlab(icon: "bolt.horizontal", label: "Reconnect Sources") {
                    pushes += 1
                    showingReconnect = true
                }

                Button("Close") {
                    if outstanding.isEmpty { onFinish() } else { confirmingDone = true }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .transition(.opacity)

        case .failed:
            EmptyView()
        }
    }

    private func FailuresList(_ failures: [LibraryBackupRestorer.Summary.Failure]) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text("Couldn't Restore")
                .font(.subheadline.weight(.semibold))

            ForEach(failures, id: \.title) { failure in
                VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                    Text(failure.title)
                        .font(.callout)
                    Text(failure.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space16)
        .background(
            .thinMaterial, in: .rect(cornerRadius: dimensions.radius.radius16, style: .continuous))
    }

    private func Failed(_ reason: String) -> some View {
        UnavailableView("Couldn't Read Backup", systemImage: "exclamationmark.triangle") {
            Text(reason)
        } actions: {
            Button("Choose a Different File") { showingPicker = true }
                .buttonStyle(.glassProminent)
                .tint(.brand)
        }
    }

    private func load(from url: URL) async {
        phase = .reading

        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        do {
            #if DEBUG
                try await DemoMode.park("settings-import-read")
            #endif

            let (backup, summary) = try await Self.read(url)
            phase = .ready(backup, summary: summary)
        } catch let error as LibraryBackupEnvelope.EnvelopeError {
            phase = .failed(envelopeMessage(error))
        } catch {
            AppLog.shared.log("backup import read failed - \(error)", category: .backup)
            phase = .failed(
                Failure(error, fallback: "Something went wrong while reading that file.").sentence)
        }
    }

    @concurrent
    nonisolated private static func read(_ url: URL) async throws -> (
        LibraryBackup, LibraryBackupSummary
    ) {
        let backup = try LibraryBackupCodec.decode(try Data(contentsOf: url))
        return (backup, LibraryBackupSummary(decoding: backup))
    }

    private func envelopeMessage(_ error: LibraryBackupEnvelope.EnvelopeError) -> String {
        switch error {
        case .badMagic:
            "That doesn't look like an Aletheia backup file."
        case .truncated, .compressionFailed:
            "That backup file is damaged."
        case .newerVersion(let version):
            "This backup was made with a newer version of the app (format v\(version)). Update to restore it."
        }
    }

    private func restore(_ backup: LibraryBackup) async {
        let manifest = LibraryBackupSummary(decoding: backup)
        phase = .restoring(summary: manifest, done: 0, total: backup.series.count)

        #if DEBUG
            try? await DemoMode.park("settings-import-restore")
        #endif

        let summary = await LibraryBackupRestorer.restore(
            backup,
            database: compositor.database,
            registry: compositor.registry,
            persistence: compositor.db,
            onProgress: { done, total in
                phase = .restoring(summary: manifest, done: done, total: total)
            }
        )
        phase = .restored(summary)
    }
}
