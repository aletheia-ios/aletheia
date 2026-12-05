//
//  DetailsOverflowMenu.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

struct DetailsOverflowMenu: View {
    let inLibrary: Bool
    let canRefresh: Bool
    let canRefreshMetadata: Bool
    let duplicates: Int
    var onRefreshChapters: () -> Void
    var onRefreshMetadata: () -> Void
    var onEditDetails: () -> Void
    var onMerge: () -> Void
    var onResetSeries: () -> Void
    var onDownloadAll: () -> Void
    var onDownloadUnread: () -> Void
    var onDownloadNext: (_ count: Int) -> Void
    var onDeleteRead: () -> Void
    var onDeleteDownloads: () -> Void
    var onMarkAll: (_ read: Bool) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let nextCounts = [5, 10, 25]
    }

    var flagged: Bool { duplicates > 0 }

    var body: some View {
        Button(action: onEditDetails) {
            Label("Edit Details", systemImage: "pencil")
        }

        Button(action: onRefreshMetadata) {
            Label("Refresh Details", systemImage: "arrow.triangle.2.circlepath")
        }
        .disabled(!canRefreshMetadata)

        Button(action: onRefreshChapters) {
            Label("Refresh Chapters", systemImage: "arrow.clockwise")
        }
        .disabled(!canRefresh)

        Button(action: onMerge) {
            if flagged {
                Label {
                    Text("Merge Into")
                } icon: {
                    FlaggedMergeIcon
                }
                Text("^[\(duplicates) possible match](inflect: true)")
            } else {
                Label("Merge Into", systemImage: "arrow.triangle.merge")
            }
        }

        Menu {
            Menu {
                Button("Next Chapter") { onDownloadNext(1) }
                ForEach(Layout.nextCounts, id: \.self) { count in
                    Button("Next \(count) Chapters") { onDownloadNext(count) }
                }
            } label: {
                Label("Download Next", systemImage: "arrow.down.to.line.circle")
            }
            .disabled(!canRefresh)

            Button(action: onDownloadUnread) {
                Label("Download Unread", systemImage: "arrow.down.circle")
            }
            .disabled(!canRefresh)

            Button(action: onDownloadAll) {
                Label("Download All", systemImage: "arrow.down.circle.fill")
            }
            .disabled(!canRefresh)

            Button(role: .destructive, action: onDeleteRead) {
                Label("Delete Read", systemImage: "checkmark.circle.badge.xmark")
            }

            Button(role: .destructive, action: onDeleteDownloads) {
                Label("Delete All", systemImage: "trash")
            }
        } label: {
            Label("Downloads", systemImage: "arrow.down.circle")
        }

        Menu {
            Button {
                onMarkAll(true)
            } label: {
                Label("Mark All as Read", systemImage: "checkmark.circle.fill")
            }

            Button {
                onMarkAll(false)
            } label: {
                Label("Mark All as Unread", systemImage: "x.circle.fill")
            }
        } label: {
            Label("Progress", systemImage: "checkmark.circle")
        }

        Divider()

        Button(role: .destructive, action: onResetSeries) {
            Label("Reset Series", systemImage: "arrow.counterclockwise")
        }
        .disabled(!inLibrary)
    }

    private var FlaggedMergeIcon: Image {
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        guard
            let symbol = UIImage(
                systemName: "arrow.triangle.merge",
                withConfiguration: UIImage.SymbolConfiguration(textStyle: .body))
        else { return Image(systemName: "arrow.triangle.merge") }

        let glyph = symbol.withTintColor(
            .label.resolvedColor(with: traits), renderingMode: .alwaysOriginal)
        let dot = dimensions.size.dot
        let size = CGSize(width: symbol.size.width + dot / 2, height: symbol.size.height + dot / 2)

        let image = UIGraphicsImageRenderer(size: size).image { _ in
            glyph.draw(at: CGPoint(x: 0, y: dot / 2))
            UIColor(Palette.dangerVivid).setFill()
            UIBezierPath(ovalIn: CGRect(x: size.width - dot, y: 0, width: dot, height: dot)).fill()
        }
        return Image(uiImage: image.withRenderingMode(.alwaysOriginal))
    }
}

struct DetailsOverflowFlag: ViewModifier {
    let shown: Bool
    var cornerRadius: CGFloat = 0

    @Environment(\.dimensions) private var dimensions

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if shown {
                    Circle()
                        .fill(.dangerVivid)
                        .frame(width: dimensions.size.dot, height: dimensions.size.dot)
                        .offset(x: outset, y: -outset)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.settle, value: shown)
    }

    private var outset: CGFloat {
        dimensions.size.dot / 2 - cornerRadius * (1 - 1 / 2.squareRoot())
    }
}
