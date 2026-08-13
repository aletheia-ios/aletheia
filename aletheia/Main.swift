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
    @State private var tab: AppTab = .home
    @State private var retaps: [AppTab: Int] = [:]

    private var selection: Binding<AppTab> {
        Binding {
            tab
        } set: { newValue in
            if newValue == tab { retaps[newValue, default: 0] += 1 }
            if newValue == .sources { bootstrap.bypass.registerTap() }
            tab = newValue
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let compositor = bootstrap.compositor {
                    Tabs
                        .environment(\.compositor, compositor)
                        .environment(\.database, compositor.database)
                } else {
                    BootstrapScreen(phase: bootstrap.phase) {
                        Task { await bootstrap.run() }
                    }
                }
            }
            .task { await bootstrap.run() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    bootstrap.compositor?.refresh.catchUp()

                #if DEBUG
                case .background:
                    if let refresh = bootstrap.compositor?.refresh {
                        Task { await refresh.rehearse() }
                    }
                #endif

                default:
                    break
                }
            }
        }
    }

    private var Tabs: some View {
        TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: .home) { HomeScreen() }
            Tab("Library", systemImage: "books.vertical", value: .library) { LibraryScreen() }
            Tab("Search", systemImage: "magnifyingglass", value: .search) {
                SearchScreen(reset: retaps[.search, default: 0])
            }
            Tab("Sources", systemImage: "plus.square.dashed", value: .sources) { SourcesScreen() }
            Tab("Activity", systemImage: "arrow.triangle.2.circlepath", value: .activity) { ActivityScreen() }
        }
    }
}
