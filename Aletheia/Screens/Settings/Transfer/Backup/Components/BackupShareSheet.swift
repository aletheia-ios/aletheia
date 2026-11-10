//
//  BackupShareSheet.swift
//  Aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import SwiftUI
import UIKit

struct BackupShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}

    func makeCoordinator() -> Access { Access(url) }

    final class Access {
        private let url: URL
        private let accessing: Bool

        init(_ url: URL) {
            self.url = url
            accessing = url.startAccessingSecurityScopedResource()
        }

        deinit {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
    }
}
