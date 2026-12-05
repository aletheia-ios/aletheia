//
//  Compositor.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import Foundation

struct Compositor: Sendable {
    let database: DatabaseClient
    let network: NetworkConfiguration

    let presenter: AuthPresenter
    let requester: AuthRequester

    let registry: Registry
    let installer: SourceInstaller
    let lists: SourceLists

    let db: Persistence
    let assets: Assets
    let refresh: Refresh
    let downloads: Downloads

    let trackers: Trackers
    let metadata: Metadata

    let recommendations: Recommendations
    let detector: Detector

    let privacy: Privacy
    let connection: Connection
    let backups: Backups
    let rules: Rules

    init(database: DatabaseClient) {
        let network = NetworkService()
        let presenter = AuthPresenter()
        let requester = AuthRequester(
            network: network,
            capturer: WebAuthCapturer(presenter: presenter, log: .shared),
            log: .shared
        )
        self.database = database
        self.network = network
        self.presenter = presenter
        self.requester = requester

        let loader = SourceLoader(database: database, requester: requester, network: network)
        let registry = Registry(
            loading: { loader.load($0) }, packages: SourcePackage.installed(), database: database)

        let installer = SourceInstaller(
            database: database, registry: registry, network: network)

        self.registry = registry
        self.installer = installer
        self.lists = SourceLists(database: database, network: network, installer: installer)

        let assets = Assets(database: database, registry: registry, network: network)
        let downloads = Downloads(database: database, registry: registry, store: assets.store)
        let refresh = Refresh(database: database, registry: registry)

        self.assets = assets
        self.downloads = downloads
        self.refresh = refresh
        self.db = Persistence(database: database, registry: registry, downloads: downloads)

        #if DEBUG
            var trackerServices: [Tracker: any TrackerService] = [
                .anilist: AniListService(network: network),
                .myAnimeList: MyAnimeListService(network: network),
                .mangaBaka: MangaBakaService(network: network),
            ]
            if DemoStore.shared != nil {
                trackerServices = Dictionary(
                    uniqueKeysWithValues: Tracker.allCases.map {
                        (
                            $0,
                            DemoTrackerService(tracker: $0, database: database)
                                as any TrackerService
                        )
                    })
            }
        #else
            let trackerServices: [Tracker: any TrackerService] = [
                .anilist: AniListService(network: network),
                .myAnimeList: MyAnimeListService(network: network),
                .mangaBaka: MangaBakaService(network: network),
            ]
        #endif
        let authority = TrackerAuthority(network: network, services: trackerServices)
        let trackers = Trackers(
            database: database, authority: authority, services: trackerServices)

        self.trackers = trackers
        self.metadata = Metadata(
            database: database, registry: registry, refresher: refresh, trackers: trackers)

        self.recommendations = Recommendations(network: network)
        self.detector = Detector(network: network)

        self.privacy = Privacy()
        self.connection = Connection()
        self.backups = Backups(database: database)
        self.rules = Rules()
    }
}
