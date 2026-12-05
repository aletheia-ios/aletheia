//
//  TrackingScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/8/2026.
//

import AuthenticationServices
import SwiftUI

struct TrackingScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.webAuthenticationSession) private var session

    @State private var connecting: Tracker?
    @State private var failure: Failure?
    @State private var disconnecting: Tracker?
    @State private var pasting: Tracker?
    @State private var connects = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                SectionHeader("Trackers")

                ForEach(Tracker.allCases) { tracker in
                    Card(tracker)
                }

                Text(
                    "Finished chapters get sent to your lists. Nothing gets pulled back unless you ask."
                )
                .font(.caption)
                .foregroundStyle(.muted)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
            .animation(.settle, value: compositor.trackers.accounts)
            .animation(.settle, value: compositor.trackers.needingSignIn)
        }
        .navigationTitle("Tracking")
        .background {
            TimelineView(.everyMinute) { _ in
                Color.clear.navigationSubtitle(subtitle)
            }
        }
        .sensoryFeedback(.success, trigger: connects)
        .alert(
            failure?.title ?? "",
            isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("OK", role: .cancel) { failure = nil }
        } message: {
            Text(failure?.message ?? "")
        }
        .alert(
            "Disconnect \(disconnecting?.name ?? "")?",
            isPresented: Binding(
                get: { disconnecting != nil }, set: { if !$0 { disconnecting = nil } })
        ) {
            Button("Disconnect", role: .destructive) {
                guard let tracker = disconnecting else { return }
                Task { await compositor.trackers.signOut(tracker) }
            }
            Button("Cancel", role: .cancel) { disconnecting = nil }
        } message: {
            Text(
                "Your links stay and nothing's removed from your list. Progress won't sync until you reconnect."
            )
        }
        .sheet(item: $pasting) { tracker in
            TrackerTokenSheet(tracker: tracker) { token in
                do {
                    #if DEBUG
                        try DemoMode.fault("settings-tracking")
                    #endif

                    try await compositor.trackers.signIn(token: token, for: tracker)
                    connects += 1
                    return nil
                } catch {
                    AppLog.shared.log("tracker sign in failed - \(error)", category: .trackers)
                    return Failure(error, fallback: "Couldn't Connect")
                }
            }
        }
        .task {
            compositor.trackers.hydrate()
            compositor.trackers.refreshCounts()
            await compositor.trackers.refreshProfiles()
        }
    }

    private var subtitle: Text {
        let trackers = compositor.trackers
        let synced = trackers.accounts.keys.compactMap { trackers.summaries[$0]?.synced }.max()

        if trackers.accounts.isEmpty {
            return Text("Sign in to sync your progress")
        } else if trackers.failing > 0 {
            return Text("^[\(trackers.failing) series](inflect: true) couldn't sync")
        } else if trackers.pending > 0 {
            return Text("\(trackers.pending) series waiting to sync")
        } else if let synced {
            return Text("Last synced \(synced, format: .relative(presentation: .named))")
        } else {
            return Text("^[\(trackers.accounts.count) account](inflect: true) connected")
        }
    }

    // MARK: Row

    private func Card(_ tracker: Tracker) -> some View {
        TrackingCard(
            tracker: tracker,
            account: compositor.trackers.accounts[tracker],
            summary: compositor.trackers.summaries[tracker],
            needsSignIn: expired(tracker),
            isWaiting: compositor.trackers.strandedAccounts.contains(tracker),
            isConnecting: connecting == tracker,
            onConnect: { connect(tracker) },
            onDisconnect: { disconnecting = tracker }
        )
    }

    private func expired(_ tracker: Tracker) -> Bool {
        compositor.trackers.needingSignIn.contains(tracker)
    }

    // MARK: Connect

    private func connect(_ tracker: Tracker) {
        guard connecting == nil else { return }

        guard !tracker.usesPastedToken else {
            pasting = tracker
            return
        }

        Task {
            connecting = tracker
            defer { connecting = nil }

            do {
                #if DEBUG
                    try DemoMode.fault("settings-tracking")
                #endif

                let authorization = try compositor.trackers.authorization(for: tracker)
                let callback = try await session.authenticate(
                    using: authorization.url,
                    callback: .customScheme(Constants.Trackers.scheme),
                    preferredBrowserSession: nil,
                    additionalHeaderFields: [:]
                )
                try await compositor.trackers.complete(callback, with: authorization)
                connects += 1
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin
            {
                return
            } catch {
                AppLog.shared.log("tracker sign in failed - \(error)", category: .trackers)
                failure = Failure(error, fallback: "Couldn't Connect")
            }
        }
    }
}
