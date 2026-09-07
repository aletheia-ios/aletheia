//
//  Main.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import SwiftUI

enum AppTab: Hashable {
    case home, library, search, sources, activity
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Launch.registerScheduledRefresh()
        Launch.registerScheduledMetadataRefresh()
        Launch.registerScheduledBackup()
        return true
    }
}

@main
struct AletheiaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppLog.shared.start()
    }

    @State private var bootstrap = Bootstrap()
    @State private var router = Router()
    @State private var retaps: [AppTab: Int] = [:]
    @State private var recommenderRestartPending = false
    @State private var pendingList: PendingList?

    private struct PendingList: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
    }

    private var selection: Binding<AppTab> {
        Binding {
            router.tab
        } set: { newValue in
            if newValue == router.tab { retaps[newValue, default: 0] += 1 }
            router.tab = newValue
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let compositor = bootstrap.compositor {
                    Tabs
                        .environment(\.compositor, compositor)
                        .environment(\.database, compositor.database)
                        .environment(\.router, router)
                        .authChallenge(from: compositor.presenter)
                        .task {
                            for await pending in await compositor.recommendationsService
                                .pendingRestartUpdates
                            {
                                recommenderRestartPending = pending
                            }
                        }
                        .alert(
                            "Recommendation Model Updated", isPresented: $recommenderRestartPending
                        ) {
                            Button("OK", role: .cancel) {}
                        } message: {
                            Text(
                                "Similar Titles uses the new model next time you open \(Constants.App.name)."
                            )
                        }
                        .sheet(item: $pendingList) { list in
                            TrustListSheet(url: list.url)
                                .environment(\.compositor, compositor)
                                .environment(\.database, compositor.database)
                                .environment(\.router, router)
                        }
                } else {
                    BootstrapScreen(phase: bootstrap.phase) {
                        Task { await bootstrap.run() }
                    }
                }
            }
            .task { await bootstrap.run() }
            .onOpenURL { open($0) }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    bootstrap.compositor?.refresh.catchUp()
                    bootstrap.compositor?.metadata.catchUp()
                    bootstrap.compositor?.backups.catchUp()

                default:
                    break
                }
            }
        }
    }

    private func open(_ url: URL) {
        guard url.scheme == "aletheia", url.host() == "add-list",
            let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "url" })?.value,
            let list = URL(string: raw), list.scheme == "https" || list.scheme == "http"
        else { return }

        router.tab = .sources
        pendingList = PendingList(url: list)
    }

    private var Tabs: some View {
        TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: .home) { HomeScreen() }
            Tab("Library", systemImage: "books.vertical", value: .library) { LibraryScreen() }
            Tab("Search", systemImage: "magnifyingglass", value: .search) {
                SearchScreen(reset: retaps[.search, default: 0])
            }
            Tab("Sources", systemImage: "plus.square.dashed", value: .sources) { SourcesScreen() }
            Tab("Activity", systemImage: "arrow.triangle.2.circlepath", value: .activity) {
                ActivityScreen()
            }
        }
    }
}
