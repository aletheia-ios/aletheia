//
//  AuthChallengeView.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/8/2026.
//

import SwiftUI
import WebKit

extension View {
    func authChallenge(from presenter: AuthPresenter) -> some View {
        let active = presenter.active

        return sheet(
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
