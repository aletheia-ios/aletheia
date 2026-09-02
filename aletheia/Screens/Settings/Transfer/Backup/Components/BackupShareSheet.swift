//
//  BackupShareSheet.swift
//  aletheia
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
}
