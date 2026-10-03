//
//  Compositor.swift
//  aletheia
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

    let recommender: Recommender
    let recommendationsService: RecommendationsService
    let impressions: Impressions
    let recommendations: Recommendations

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
        let registry = Registry(loading: { loader.load() }, database: database)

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

        let trackerServices: [Tracker: any TrackerService] = [
            .anilist: AniListService(network: network),
            .myAnimeList: MyAnimeListService(network: network),
            .mangaBaka: MangaBakaService(network: network),
        ]
        let authority = TrackerAuthority(network: network, services: trackerServices)
        let trackers = Trackers(
            database: database, authority: authority, services: trackerServices)

        self.trackers = trackers
        self.metadata = Metadata(
            database: database, registry: registry, refresher: refresh, trackers: trackers)

        let recommendationsService = RecommendationsService(options: RecommendationModelOption.all)

        self.recommendationsService = recommendationsService
        self.recommender = recommendationsService
        self.impressions = Impressions(database: database)
        self.recommendations = Recommendations(database: database)

        self.privacy = Privacy()
        self.connection = Connection()
        self.backups = Backups(database: database)
        self.rules = Rules()
    }
}
