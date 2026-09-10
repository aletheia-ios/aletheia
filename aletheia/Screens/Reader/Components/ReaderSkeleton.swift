//
//  ReaderSkeleton.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/8/2026.
//

import SwiftUI

struct ReaderSkeleton: View {
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let page: CGFloat = 1.435
        static let card: CGFloat = 116
        static let fill: Double = 0.12
    }

    var body: some View {
        ZStack {
            Page

            VStack {
                Spacer(minLength: 0)
                Card
            }
            .padding(dimensions.screenMargin)
        }
        .shimmer()
    }
}

extension ReaderSkeleton {
    fileprivate var Page: some View {
        GeometryReader { proxy in
            Block(cornerRadius: 0)
                .frame(
                    width: proxy.size.width,
                    height: min(proxy.size.height, proxy.size.width * Layout.page)
                )
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
    }

    fileprivate var Card: some View {
        Block(cornerRadius: dimensions.radius.radius28)
            .frame(height: Layout.card)
    }

    fileprivate func Block(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(.white.opacity(Layout.fill))
    }
}
