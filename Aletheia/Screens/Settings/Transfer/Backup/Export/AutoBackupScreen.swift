//
//  AutoBackupScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct AutoBackupScreen: View {
    @AppStorage(Preferences.Key.autoBackupInterval)
    private var interval: AutoBackupInterval = Preferences.Default.autoBackupInterval

    @AppStorage(Preferences.Key.autoBackupKeep)
    private var keep = Preferences.Default.autoBackupKeep

    @State private var choosing = false
    @State private var health: BackupLocation.Health = .unset
    @State private var failure: Failure?
    @State private var showingRecent = false
    @State private var pushes = 0

    @Environment(\.compositor) private var compositor

    private enum Rule {
        static let keepOptions = [3, 5, 10, 20]
    }

    @concurrent
    nonisolated private static func currentHealth() async -> BackupLocation.Health {
        BackupLocation.health
    }

    var body: some View {
        Form {
            Section {
                Button(action: {
                    #if DEBUG
                        if DemoMode.faults("settings-backup-folder") {
                            failure = Failure(
                                CocoaError(.fileReadNoPermission),
                                fallback: "Couldn't Use That Folder")
                            return
                        }
                    #endif

                    choosing = true
                }) {
                    LabeledContent("Folder", value: folderLabel)
                }

                if BackupLocation.isChosen {
                    Button("Forget This Folder", role: .destructive) {
                        BackupLocation.clear()
                        interval = .off
                        health = BackupLocation.health
                    }
                }
            } header: {
                Text("Where")
            } footer: {
                Text(whereFooter)
            }

            Section {
                Picker("Automatic Backup", selection: $interval) {
                    ForEach(AutoBackupInterval.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .disabled(!BackupLocation.isChosen)

                Picker("Keep", selection: $keep) {
                    ForEach(Rule.keepOptions, id: \.self) { option in
                        Text("^[\(option) backup](inflect: true)").tag(option)
                    }
                }
                .disabled(interval == .off)
            } header: {
                Text("Schedule")
            } footer: {
                Text(scheduleFooter)
            }

            Section {
                Banner(
                    "Recent Backups",
                    message: "Backups currently in the folder",
                    systemImage: "clock.arrow.circlepath",
                    tone: .brand,
                    action: {
                        pushes += 1
                        showingRecent = true
                    }
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            if let ran = compositor.backups.ranDate {
                Section {
                    LabeledContent("Last Backup") {
                        LiveRelativeText(date: ran)
                    }

                    if compositor.backups.isOverdue {
                        LabeledContent("Next Backup") {
                            Text("Overdue")
                                .foregroundStyle(.warningText)
                        }
                    } else if let next = compositor.backups.nextDate {
                        LabeledContent("Next Backup") {
                            LiveRelativeText(date: next)
                        }
                    }
                } header: {
                    Text("History")
                }
            }

            if let reason = compositor.backups.failure {
                Section {
                    Text(reason)
                        .font(.subheadline)
                        .foregroundStyle(Palette.warningText)
                } header: {
                    Text("Last Attempt")
                }
            }

            #if DEBUG
                Section {
                    Button("Back Up Now") {
                        Task { await compositor.backups.run(debug: true) }
                    }
                    .disabled(!BackupLocation.isChosen || compositor.backups.isRunning)
                } header: {
                    Text("Debug")
                }
            #endif
        }
        .navigationTitle("Auto Backup")
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingRecent) {
            RecentBackupsScreen()
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                do {
                    try BackupLocation.choose(url)
                } catch {
                    AppLog.shared.log(
                        "backup folder selection failed - \(error)", category: .backup)
                    failure = Failure(error, fallback: "Couldn't Use That Folder")
                }
                health = BackupLocation.health
            case .failure:
                break
            }
        }
        .alert(
            failure?.title ?? "",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) { failure = nil }
        } message: {
            Text(failure?.message ?? "")
        }
        .task { health = await Self.currentHealth() }
        .onChange(of: interval) { _, _ in compositor.backups.schedule() }
        .onChange(of: health) { _, _ in compositor.backups.schedule() }
    }

    private var folderLabel: String {
        switch health {
        case .unset: "Choose"
        case .folder(let name): name
        case .unreachable(let name): name ?? "Unavailable"
        }
    }

    private var whereFooter: String {
        switch health {
        case .unset:
            "Choose a folder in Files. Automatic backups can't run until you do. A folder in iCloud Drive keeps your backups if this device is lost."
        case .folder(let name):
            "Backups go to \(name) in Files."
        case .unreachable(let name):
            "\(name ?? "That folder") can't be reached. It may have been renamed, moved, or its account signed out. Choose it again."
        }
    }

    private var scheduleFooter: String {
        guard BackupLocation.isChosen else {
            return "Choose a folder first."
        }

        guard interval != .off else {
            return "Automatic backups are off. Manual export still works."
        }

        return
            "Once a \(interval.unit), whenever iOS can run it: usually overnight, sometimes not until you next open the app. Older backups past the number you keep are deleted."
    }
}
