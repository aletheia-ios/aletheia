//
//  MetadataRefreshSettingsScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 17/8/2026.
//

import BackgroundTasks
import SwiftUI

struct MetadataRefreshSettingsScreen: View {
    @AppStorage(Preferences.Key.metadataRefreshInterval)
    private var interval: MetadataRefreshInterval = Preferences.Default.metadataRefreshInterval

    @AppStorage(Preferences.Key.metadataSkipCompleted)
    private var skipCompleted = Preferences.Default.metadataSkipCompleted

    @AppStorage(Preferences.Key.metadataSkipUnread)
    private var skipUnread = Preferences.Default.metadataSkipUnread

    @AppStorage(Preferences.Key.metadataSkipNotStarted)
    private var skipNotStarted = Preferences.Default.metadataSkipNotStarted

    @Environment(\.compositor) private var compositor
    @Environment(\.scenePhase) private var scenePhase

    #if DEBUG
        @State private var armed: Armed = .none

        private enum Armed: Equatable {
            case none
            case soon
            case at(Date)
        }
    #endif

    var body: some View {
        Form {
            Section {
                Picker("Check Every", selection: $interval) {
                    ForEach(MetadataRefreshInterval.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
            } header: {
                Text("Automatic")
            } footer: {
                Text(footer)
            }

            Section {
                Toggle("Skip Finished Series", isOn: $skipCompleted)
                Toggle("Skip Series with Unread Chapters", isOn: $skipUnread)
                Toggle("Skip Series You Haven't Started", isOn: $skipNotStarted)
            } header: {
                Text("What to Check")
            } footer: {
                Text(skipFooter)
            }

            #if DEBUG
                Section {
                    Toggle("Run at the Next Opportunity", isOn: asap)
                        .disabled(interval == .off)
                        .sensoryFeedback(.selection, trigger: armed)
                } header: {
                    Text("Debug")
                } footer: {
                    Text(scheduleFooter)
                }
            #endif
        }
        #if DEBUG
            .task { armed = await pendingRun() }
            .onChange(of: compositor.metadata.isRunning) { _, running in
                guard !running else { return }
                Task { armed = await pendingRun() }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { armed = await pendingRun() }
            }
        #endif
        .navigationTitle("Detail Updates")
        .navigationSubtitle("When covers, descriptions and status refresh")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: interval) { _, _ in
            compositor.metadata.schedule()

            #if DEBUG
                Task { armed = await pendingRun() }
            #endif
        }
    }

    private var footer: String {
        interval == .off
            ? "Series details are only refreshed when you refresh a series yourself."
            : "iOS decides when this runs, usually overnight while charging. Runs a lot less often than chapter checks."
    }

    private var skipFooter: String {
        var lines: [String] = []

        if skipCompleted {
            lines.append(
                "Finished series are skipped. If one starts up again you won't see it until you open it."
            )
        }
        if skipUnread {
            lines.append("Series with chapters you haven't read yet are skipped.")
        }
        if skipNotStarted {
            lines.append("Series you've never opened are skipped.")
        }

        return lines.isEmpty
            ? "Every series in your library is checked."
            : lines.joined(separator: "\n\n")
    }

    #if DEBUG
        private var asap: Binding<Bool> {
            Binding(
                get: { armed == .soon },
                set: { on in
                    compositor.metadata.schedule(asap: on)
                    Task { armed = await pendingRun() }
                }
            )
        }

        private func pendingRun() async -> Armed {
            let request = await BGTaskScheduler.shared.pendingTaskRequests()
                .first { $0.identifier == Constants.Tasks.scheduledMetadataRefresh }

            guard let request else { return .none }
            guard let earliest = request.earliestBeginDate else { return .soon }
            return .at(earliest)
        }

        private var scheduleFooter: String {
            guard interval != .off else { return "Turn automatic checks on to schedule one." }

            #if targetEnvironment(simulator)
                return
                    "Doesn't work in the simulator. Use a device."
            #else
                switch armed {
                case .none:
                    return "No run is scheduled."
                case .soon:
                    return
                        "Scheduled, no wait. iOS still decides when (usually idle and charging). Clears after a run."
                case .at(let date):
                    return
                        "A run is scheduled for \(date.formatted(date: .abbreviated, time: .shortened)) at the earliest. Turn on to skip the wait."
                }
            #endif
        }
    #endif
}

// MARK: - Previews

#Preview {
    NavigationStack {
        MetadataRefreshSettingsScreen()
    }
}
