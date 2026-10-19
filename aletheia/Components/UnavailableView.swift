//
//  UnavailableView.swift
//  aletheia
//
//  Created by Angelo Carasig on 19/10/2026.
//

import SwiftUI

struct UnavailableView<Icon: View, Description: View, Actions: View>: View {
    let title: Text
    @ViewBuilder var icon: Icon
    @ViewBuilder var description: Description
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            Label {
                title
                    .font(.subheadline)
                    .fontWeight(.semibold)
            } icon: {
                icon
                    .font(.title2)
            }
        } description: {
            description
                .font(.footnote)
        } actions: {
            actions
                .font(.footnote)
        }
    }
}

extension UnavailableView where Icon == Image {
    init(
        _ titleKey: LocalizedStringKey,
        systemImage: String,
        @ViewBuilder description: () -> Description,
        @ViewBuilder actions: () -> Actions
    ) {
        self.init(
            title: Text(titleKey), icon: { Image(systemName: systemImage) },
            description: description, actions: actions)
    }

    @_disfavoredOverload
    init<S: StringProtocol>(
        _ title: S,
        systemImage: String,
        @ViewBuilder description: () -> Description,
        @ViewBuilder actions: () -> Actions
    ) {
        self.init(
            title: Text(title), icon: { Image(systemName: systemImage) },
            description: description, actions: actions)
    }
}

extension UnavailableView where Icon == Image, Actions == EmptyView {
    init(
        _ titleKey: LocalizedStringKey,
        systemImage: String,
        @ViewBuilder description: () -> Description
    ) {
        self.init(titleKey, systemImage: systemImage, description: description) { EmptyView() }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(
        _ title: S,
        systemImage: String,
        @ViewBuilder description: () -> Description
    ) {
        self.init(title, systemImage: systemImage, description: description) { EmptyView() }
    }
}

extension UnavailableView where Icon == Image, Description == Text, Actions == EmptyView {
    static func search(text: String) -> Self {
        UnavailableView("No Results for \u{201C}\(text)\u{201D}", systemImage: "magnifyingglass") {
            Text("Check the spelling or try a new search.")
        }
    }
}
