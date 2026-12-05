//
//  RecentBackupsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI

struct RecentBackupsScreen: View {
    @AppStorage(Preferences.Key.autoBackupInterval)
    private var interval: AutoBackupInterval = Preferences.Default.autoBackupInterval

    @State private var entries: [Entry] = []
    @State private var health: BackupLocation.Health = .unset
    @State private var loaded = false
    @State private var sharing: File?
    @State private var restoring: File?
    @State private var deleting: Entry?
    @State private var showingAuto = false
    @State private var pushes = 0

    struct File: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
    }

    struct Entry: Identifiable, Hashable {
        let url: URL
        let name: String
        let date: Date
        let bytes: Int
        let automatic: Bool
        let debug: Bool

        var id: URL { url }

        var detail: String {
            let size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
            return "\(date.formatted(date: .abbreviated, time: .shortened)) · \(size)"
        }
    }

    var body: some View {
        Group {
            if !loaded {
                Spinner()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if entries.isEmpty {
                Unavailable
            } else {
                Listing
            }
        }
        .animation(.settle, value: entries)
        .navigationTitle("Recent Backups")
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingAuto) {
            AutoBackupScreen()
        }
        .sheet(item: $sharing) { file in
            BackupShareSheet(url: file.url)
        }
        .sheet(item: $restoring) { file in
            NavigationStack {
                BackupImportScreen(onFinish: { restoring = nil }, file: file.url)
            }
        }
        .alert(
            "Delete \(deleting?.name ?? "")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { entry in
            Button("Delete", role: .destructive) { delete(entry) }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: { _ in
            Text("This deletes the file from your backup folder. It can't be undone.")
        }
        .task { await load() }
        .onChange(of: restoring) { _, file in
            if file == nil { Task { await load() } }
        }
    }

    private var Listing: some View {
        List {
            Section {
                ScheduleBanner
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(entries) { entry in
                    Row(entry)
                }
            }
        }
    }

    private var ScheduleBanner: some View {
        Banner(
            title: Text("Auto Backup"),
            message: Text(scheduleSummary),
            systemImage: "externaldrive.badge.timemachine",
            tone: .brand,
            action: {
                pushes += 1
                showingAuto = true
            }
        )
    }

    private func Row(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(entry.name)
                    .font(.subheadline)
                    .lineLimit(1)

                if entry.automatic {
                    Badge(
                        entry.debug ? "Debug" : "Automatic",
                        tone: entry.debug ? .warning : .neutral,
                        size: .compact
                    )
                }
            }

            Text(entry.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .contentShape(.rect)
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry }
            Button("Share", systemImage: "square.and.arrow.up") { sharing = File(url: entry.url) }
                .tint(.brand)
        }
        .tappable { restoring = File(url: entry.url) }
    }

    @ViewBuilder
    private var Unavailable: some View {
        switch health {
        case .unset:
            UnavailableView("No Backup Folder", systemImage: "folder.badge.questionmark") {
                Text("Set a backup folder and automatic backups show up here.")
            } actions: {
                OpenAutoBackup
            }

        case .unreachable(let name):
            UnavailableView("Folder Unavailable", systemImage: "folder.badge.questionmark") {
                Text(
                    "\(name ?? "Your backup folder") can't be reached. It may have been renamed, moved, or its account signed out."
                )
            } actions: {
                OpenAutoBackup
            }

        case .folder(let name):
            UnavailableView("No Backups Yet", systemImage: "clock.arrow.circlepath") {
                Text(
                    interval == .off
                        ? "Automatic backups are off, so nothing has been written to \(name) yet."
                        : "Nothing yet, check back after the next automatic backup."
                )
            } actions: {
                OpenAutoBackup
            }
        }
    }

    private var OpenAutoBackup: some View {
        Button("Open Auto Backup") {
            pushes += 1
            showingAuto = true
        }
        .buttonStyle(.glassProminent)
        .tint(.brand)
    }

    private var scheduleSummary: String {
        switch interval {
        case .off: "Turn on automatic backups"
        default: "About once a \(interval.unit)"
        }
    }

    private func load() async {
        #if DEBUG
            do { try await DemoMode.park("settings-recent-backups") } catch { return }
        #endif

        (health, entries) = await Self.scan()
        loaded = true
    }

    @concurrent
    nonisolated private static func scan() async -> (BackupLocation.Health, [Entry]) {
        let health = BackupLocation.health

        let entries: [Entry] =
            (try? BackupLocation.withFolder { folder in
                let urls =
                    (try? FileManager.default.contentsOfDirectory(
                        at: folder,
                        includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                        options: [.skipsHiddenFiles]
                    )) ?? []

                return
                    urls
                    .filter { $0.pathExtension == Constants.Backup.fileExtension }
                    .compactMap { url -> Entry? in
                        let values = try? url.resourceValues(forKeys: [
                            .contentModificationDateKey, .fileSizeKey,
                        ])
                        return Entry(
                            url: scoped(url),
                            name: url.deletingPathExtension().lastPathComponent,
                            date: values?.contentModificationDate ?? .distantPast,
                            bytes: values?.fileSize ?? 0,
                            automatic: Constants.Backup.isAutomatic(url),
                            debug: Constants.Backup.isDebug(url)
                        )
                    }
                    .sorted { $0.date > $1.date }
            }) ?? []

        return (health, entries)
    }

    nonisolated private static func scoped(_ url: URL) -> URL {
        var stale = false
        guard
            let data = try? url.bookmarkData(),
            let resolved = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale)
        else { return url }

        return resolved
    }

    private func delete(_ entry: Entry) {
        try? BackupLocation.withFolder { _ in
            try FileManager.default.removeItem(at: entry.url)
        }
        deleting = nil
        Task { await load() }
    }
}
