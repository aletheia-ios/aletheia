//
//  Main.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/7/2026.
//

import SwiftUI

@main
struct AletheiaApp: App {
    private static let compositor = Compositor()

    init() {
        guard !Constants.App.isPreview else { return }

        Self.compositor.registry.seed()
        Self.compositor.db.clean()
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Home", systemImage: "house") { HomeScreen() }
                Tab("Library", systemImage: "books.vertical") { LibraryScreen() }
                Tab("Search", systemImage: "magnifyingglass") { SearchScreen() }
                Tab("Sources", systemImage: "plus.square.dashed") { SourcesScreen() }
                Tab("Activity", systemImage: "arrow.triangle.2.circlepath") { ActivityScreen() }
            }
            .environment(\.compositor, Self.compositor)
            .environment(\.database, .client)
        }
    }
}
