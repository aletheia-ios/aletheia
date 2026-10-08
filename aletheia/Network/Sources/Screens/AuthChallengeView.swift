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
    static let visibleSide: CGFloat = 1
}

struct AuthChallengeView: View {
    let page: WebPage
    let generation: Int
    @Bindable var presenter: AuthPresenter

    var body: some View {
        Group {
            if current && presenter.phase == .covert {
                WebView(page)
                    .opacity(Mount.opacity)
                    .mask(alignment: .topLeading) {
                        Rectangle().frame(width: Mount.visibleSide, height: Mount.visibleSide)
                    }
                    .accessibilityHidden(true)
                    .onDisappear { presenter.cleared() }
            } else {
                EmptyView()
            }
        }
        .ignoresSafeArea()
        .sheet(isPresented: raised, onDismiss: { presenter.dismissed() }) {
            AuthChallengeSheet(
                page: page,
                maneuver: presenter.maneuver,
                onClose: { presenter.onDismiss?() }
            )
        }
    }

    private var current: Bool { presenter.generation == generation }

    private var raised: Binding<Bool> {
        Binding(
            get: { current && presenter.phase == .raised },
            set: { if !$0 { presenter.onDismiss?() } })
    }
}

struct AuthChallengeSheet: View {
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
            .navigationSubtitle(Text(verbatim: page.url?.host() ?? ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", action: onClose)
                }
            }
        }
    }
}
