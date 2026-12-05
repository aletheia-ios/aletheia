//
//  RefreshSettingsScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import BackgroundTasks
import SwiftUI

struct RefreshSettingsScreen: View {
    @AppStorage(Preferences.Key.refreshAutomatic)
    private var automatic = Preferences.Default.refreshAutomatic

    @AppStorage(Preferences.Key.refreshSkipCompleted)
    private var skipCompleted = Preferences.Default.refreshSkipCompleted

    @AppStorage(Preferences.Key.refreshSkipUnread)
    private var skipUnread = Preferences.Default.refreshSkipUnread

    @AppStorage(Preferences.Key.refreshSkipNotStarted)
    private var skipNotStarted = Preferences.Default.refreshSkipNotStarted

    @AppStorage(Preferences.Key.refreshSkipRecentInterval)
    private var skipRecentInterval = Preferences.Default.refreshSkipRecentInterval

    @Environment(\.compositor) private var compositor
    @Environment(\.scenePhase) private var scenePhase

    @State private var refreshStatus: UIBackgroundRefreshStatus = .available
    @State private var showingCollections = false
    @State private var pushes = 0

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
            if showsRefreshDisabled {
                Section {
                    Banner(
                        "Background App Refresh is off",
                        message:
                            "Turn it on in Settings > General > Background App Refresh, or your library is only checked when you open the app",
                        systemImage: "arrow.trianglehead.2.clockwise.rotate.90",
                        action: openSettings
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            Section {
                Toggle("Check Automatically", isOn: $automatic)
            } header: {
                Text("Automatic")
            } footer: {
                Text(
                    automatic
                        ? "iOS chooses when this runs, usually while the device is idle or charging. If it hasn't run in a while, it runs when you open the app."
                        : "Your library is only checked when you refresh it yourself.")
            }

            Section {
                Banner(
                    "Collections",
                    message: "A collection can skip chapter updates for its series",
                    systemImage: "rectangle.stack.badge.person.crop",
                    tone: .brand,
                    action: {
                        pushes += 1
                        showingCollections = true
                    }
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                Toggle("Skip Finished Series", isOn: $skipCompleted)
                Toggle("Skip Series with Unread Chapters", isOn: $skipUnread)
                Toggle("Skip Series You Haven't Started", isOn: $skipNotStarted)

                Picker("Skip Recently Checked", selection: $skipRecentInterval) {
                    ForEach(SkipRecentInterval.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
            } header: {
                Text("What to Check")
            } footer: {
                Text(footer)
            }

            #if DEBUG
                Section {
                    Toggle("Run When iOS Next Available", isOn: asap)
                        .disabled(!automatic)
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
            .onChange(of: compositor.refresh.isRunning) { _, running in
                guard !running else { return }
                Task { armed = await pendingRun() }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { armed = await pendingRun() }
            }
        #endif
        .navigationTitle("Chapter Updates")
        .navigationSubtitle("Checking for new chapters in the background")
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingCollections) {
            CollectionSettingsListScreen()
        }
        .onChange(of: automatic) { _, on in
            compositor.refresh.schedule()

            #if DEBUG
                Task { armed = await pendingRun() }
            #endif

            guard on else { return }
            Task { await Notifier.promote() }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.backgroundRefreshStatusDidChangeNotification
            )
        ) { _ in
            refreshStatus = UIApplication.shared.backgroundRefreshStatus
        }
        .onAppear { refreshStatus = UIApplication.shared.backgroundRefreshStatus }
    }

    private var showsRefreshDisabled: Bool {
        #if DEBUG
            if DemoMode.holds("refresh-bg-off") || DemoMode.holds("refresh-denied") {
                return automatic
            }
        #endif

        return automatic && refreshStatus == .denied
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    #if DEBUG
        private var asap: Binding<Bool> {
            Binding(
                get: { armed == .soon },
                set: { on in
                    compositor.refresh.schedule(asap: on)
                    Task { armed = await pendingRun() }
                }
            )
        }

        private func pendingRun() async -> Armed {
            let request = await BGTaskScheduler.shared.pendingTaskRequests()
                .first { $0.identifier == Constants.Tasks.scheduledRefresh }

            guard let request else { return .none }
            guard let earliest = request.earliestBeginDate else { return .soon }
            return .at(earliest)
        }

        private var scheduleFooter: String {
            guard automatic else { return "Turn automatic checks on to schedule one." }

            #if targetEnvironment(simulator)
                return
                    "Simulator can't schedule this. Try it on a device."
            #else
                switch armed {
                case .none:
                    return "No run is scheduled."
                case .soon:
                    return
                        "Scheduled, no wait. iOS still decides when (usually idle and charging). Clears after a run."
                case .at(let date):
                    return
                        "A run is scheduled for \(date.formatted(date: .abbreviated, time: .shortened)) at the earliest. Turn this on to drop that wait."
                }
            #endif
        }
    #endif

    private var footer: String {
        var lines: [String] = []

        if skipCompleted {
            lines.append("Finished series are skipped.")
        }
        if skipUnread {
            lines.append("Series with chapters you haven't read yet are skipped.")
        }
        if skipNotStarted {
            lines.append("Series you've never opened are skipped.")
        }
        if let days = skipRecentInterval.days {
            let unit = days == 1 ? "day" : "days"
            lines.append("Series checked in the last \(days) \(unit) are skipped.")
        }

        return lines.isEmpty
            ? "Every series in your library is checked."
            : lines.joined(separator: "\n\n")
    }
}
