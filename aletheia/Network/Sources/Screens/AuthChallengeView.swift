//
//  AuthChallengeView.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI
import WebKit

private enum Mount {
    static let opacity: Double = 0.015
}

extension View {
    func authChallenge(from presenter: AuthPresenter) -> some View {
        let active = presenter.active
        let mounted = presenter.mounted

        return overlay {
            if let mounted, active == nil {
                WebView(mounted)
                    .opacity(Mount.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .sheet(
            item: Binding(get: { active }, set: { if $0 == nil { presenter.hide() } })
        ) { challenge in
            AuthChallengeView(
                page: challenge.page,
                maneuver: challenge.maneuver,
                onClose: { presenter.hide() }
            )
        }
    }
}

struct AuthChallengeView: View {
    let page: WebPage
    let maneuver: String
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(maneuver)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()

                WebView(page)
            }
            .navigationTitle("Verify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { onClose() }
                }
            }
        }
    }
}
