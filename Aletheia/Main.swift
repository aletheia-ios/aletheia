//
//  Main.swift
//  Aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import Kingfisher
import SwiftUI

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

    @State private var bootstrap = Bootstrap()
    @State private var router = Router()
    @State private var retaps: [AppTab: Int] = [:]
    @State private var tabTaps = 0
    @State private var pendingList: PendingList?
    @AppStorage(ReaderSettings.incognitoModeKey) private var incognitoMode: IncognitoMode = .off

    private struct PendingList: Identifiable, Hashable {
        let url: URL
        var id: URL { url }
    }

    init() {
        AppLog.shared.start()
        CrashReports.shared.start()
        PerformanceReports.shared.start()
        KingfisherManager.shared.defaultOptions = [.cacheSerializer(DownloadedBytesSerializer())]
        Self.configureImageCache()
        #if DEBUG
            if DemoURLProtocol.store != nil {
                let images = KingfisherManager.shared.downloader.sessionConfiguration
                DemoURLProtocol.install(on: images)
                KingfisherManager.shared.downloader.sessionConfiguration = images
            }
        #endif
        FrameMonitor.shared.start()
    }

    static let imageMemoryLimit = 48 * 1024 * 1024

    static func configureImageCache() {
        ImageCache.default.memoryStorage.config.totalCostLimit = imageMemoryLimit
    }

    private var selection: Binding<AppTab> {
        Binding {
            router.tab
        } set: { newValue in
            tabTaps += 1
            if newValue == router.tab { retaps[newValue, default: 0] += 1 }
            if newValue != router.tab, let interval = newValue.readyInterval {
                Signposts.begin(interval)
            }
            router.tab = newValue
        }
    }

    var body: some Scene {
        WindowGroup {
            Root
                .task { await bootstrap.run() }
                .onOpenURL { open($0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background {
                        bootstrap.compositor?.recommendations.release("background")
                    }
                    guard phase == .active else { return }
                    bootstrap.compositor?.refresh.catchUp()
                    bootstrap.compositor?.metadata.catchUp()
                    bootstrap.compositor?.backups.catchUp()
                }
                .task {
                    for await _ in NotificationCenter.default.notifications(
                        named: UIApplication.didReceiveMemoryWarningNotification)
                    {
                        bootstrap.compositor?.recommendations.release("memory warning")
                    }
                }
                .animation(.settle, value: incognitoMode)
        }
    }

    @ViewBuilder
    private var Root: some View {
        if let compositor = bootstrap.compositor {
            Session(compositor)
        } else {
            BootstrapScreen(phase: bootstrap.phase) {
                Task { await bootstrap.run() }
            }
        }
    }

    private func Session(_ compositor: Compositor) -> some View {
        Tabs
            .scrollEdgeEffectStyle(.soft, for: .top)
            .environment(\.compositor, compositor)
            .environment(\.database, compositor.database)
            .environment(\.router, router)
            .sheet(item: $pendingList) { list in
                TrustListSheet(url: list.url)
                    .scrollEdgeEffectStyle(.soft, for: .top)
                    .environment(\.compositor, compositor)
                    .environment(\.database, compositor.database)
                    .environment(\.router, router)
            }
            .alert(
                "Download on Mobile Data?",
                isPresented: Binding(
                    get: { compositor.downloads.asking }, set: { compositor.downloads.asking = $0 })
            ) {
                Button("Download") { compositor.downloads.approve() }
                Button("Wait for Wi-Fi", role: .cancel) { compositor.downloads.decline() }
            } message: {
                Text("You're not on Wi-Fi. Downloads can wait and start on their own once you are.")
            }
    }

    @ViewBuilder
    private var Tabs: some View {
        let tabs = TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: .home) { HomeScreen() }
            Tab("Library", systemImage: "books.vertical", value: .library) { LibraryScreen() }
            Tab("Search", systemImage: "magnifyingglass", value: .search) {
                SearchScreen(reset: retaps[.search, default: 0])
            }
            Tab("Sources", systemImage: "plus.square.dashed", value: .sources) { SourcesScreen() }
            Tab("Activity", systemImage: "chart.bar.xaxis", value: .activity) {
                ActivityScreen()
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: tabTaps)

        if #available(iOS 26.1, *) {
            tabs.tabViewBottomAccessory(isEnabled: incognitoMode != .off && !router.isReading) {
                IncognitoBar()
            }
        } else {
            tabs
        }
    }

    private func open(_ url: URL) {
        guard let list = SourceLists.candidate(link: url) else { return }

        router.tab = .sources
        pendingList = PendingList(url: list)
    }
}
