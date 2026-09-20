//
//  DetailsActions.swift
//  aletheia
//
//  Created by Angelo Carasig on 6/8/2026.
//

import SwiftUI

struct DetailsActions: View {
    let inLibrary: Bool
    let isSaving: Bool
    let canToggle: Bool
    let canRefresh: Bool
    let canRefreshMetadata: Bool
    let status: Status
    let collections: [DetailsComposer.Library.Collection]
    var onToggleLibrary: () -> Void
    var onSetStatus: (Status) -> Void
    var onToggleCollection: (Int64) -> Void
    var onCreateCollection: () -> Void
    var onRefreshChapters: () -> Void
    var onRefreshMetadata: () -> Void
    var onEditDetails: () -> Void
    var onMerge: () -> Void
    var onResetSeries: () -> Void = {}

    @Environment(\.dimensions) private var dimensions

    private enum Layout {
        static let contentLines = 1
        static let detachedOpacity: Double = 0.3
    }

    private struct Square: ViewModifier {
        var tint: Color?
        var label: Color?
        var detached = false

        @Environment(\.dimensions) private var dimensions

        func body(content: Content) -> some View {
            content
                .fontWeight(.medium)
                .foregroundStyle(detached ? AnyShapeStyle(.tertiary) : AnyShapeStyle(label ?? .primary))
                .lineLimit(Layout.contentLines)
                .frame(width: dimensions.size.controlL, height: dimensions.size.controlL)
                .glassEffect(
                    glass,
                    in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
                )
                .grayscale(detached ? 1 : 0)
                .opacity(detached ? Layout.detachedOpacity : 1)
        }

        private var glass: Glass {
            guard let tint, !detached else { return .regular }
            return .regular.tint(tint).interactive()
        }
    }

    var body: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            HStack(spacing: dimensions.spacing.space8) {
                Primary
                StatusAction
                CollectionsAction
                Overflow
            }
        }
        .frame(height: dimensions.size.controlL)
        .animation(.snappy, value: inLibrary)
        .animation(.snappy, value: isSaving)
        .animation(.snappy, value: status)
        .animation(.snappy, value: collectionCount)
    }

    private var Primary: some View {
        Group {
            if isSaving {
                ProgressView()
                    .tint(label(inLibrary))
            } else {
                Label(
                    inLibrary ? "In Library" : "Add to Library",
                    systemImage: inLibrary ? "heart.fill" : "plus"
                )
            }
        }
        .lineLimit(Layout.contentLines)
        .fontWeight(.medium)
        .padding(.horizontal, dimensions.spacing.space8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(label(inLibrary))
        .glassEffect(
            inLibrary ? .regular.tint(Palette.textPrimary).interactive() : .regular.interactive(),
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
        .tappable(action: onToggleLibrary)
        .disabled(!canToggle)
        .accessibilityIdentifier("details.library")
    }

    private func fill(_ on: Bool) -> Color? {
        on ? .textPrimary : nil
    }

    private func label(_ on: Bool) -> Color {
        on ? .canvas : .textPrimary
    }

    private var StatusAction: some View {
        Menu {
            Picker("Status", selection: statusBinding) {
                ForEach(Status.allCases, id: \.self) { value in
                    Label(value.label, systemImage: value.icon).tag(value)
                }
            }
        } label: {
            Label(status.label, systemImage: status.icon)
                .labelStyle(.iconOnly)
                .contentTransition(.symbolEffect(.replace))
                .animation(.settle, value: status)
                .modifier(
                    Square(
                        tint: status.surface,
                        label: status.onSurface,
                        detached: !inLibrary
                    )
                )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Reading status")
        .accessibilityValue(status.label)
        .disabled(!inLibrary || isSaving)
    }

    private var statusBinding: Binding<Status> {
        Binding(get: { status }, set: onSetStatus)
    }

    private var collectionCount: Int {
        collections.count(where: \.contains)
    }

    private var CollectionsAction: some View {
        Menu {
            ForEach(collections) { collection in
                Toggle(isOn: collectionBinding(collection)) {
                    Text(collection.name)
                    Text("^[\(collection.count) series](inflect: true)")
                }
            }
            .menuActionDismissBehavior(.disabled)

            Divider()

            Button("New Collection", systemImage: "plus", action: onCreateCollection)
        } label: {
            Image(systemName: collectionCount > 0 ? "rectangle.stack.fill" : "rectangle.stack")
                .contentTransition(.symbolEffect(.replace))
                .animation(.settle, value: collectionCount > 0)
                .modifier(
                    Square(
                        tint: fill(collectionCount > 0),
                        label: collectionCount > 0 ? label(true) : nil,
                        detached: !inLibrary
                    )
                )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .disabled(!inLibrary || isSaving)
        .accessibilityLabel("Collections")
        .accessibilityValue("^[\(collectionCount) collection](inflect: true) joined")
    }

    private func collectionBinding(_ collection: DetailsComposer.Library.Collection) -> Binding<Bool> {
        Binding(get: { collection.contains }, set: { _ in onToggleCollection(collection.id) })
    }

    private var Overflow: some View {
        Menu {
            DetailsOverflowMenu(
                inLibrary: inLibrary,
                canRefresh: canRefresh,
                canRefreshMetadata: canRefreshMetadata,
                onRefreshChapters: onRefreshChapters,
                onRefreshMetadata: onRefreshMetadata,
                onEditDetails: onEditDetails,
                onMerge: onMerge,
                onResetSeries: onResetSeries
            )
        } label: {
            Image(systemName: "ellipsis")
                .modifier(Square(tint: fill(true), label: label(true)))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("More actions")
    }

}

private enum Tint {
    static let opacity: Double = 0.25
}

extension Status {
    var label: String {
        switch self {
        case .reading: "Reading"
        case .completed: "Finished"
        case .paused: "Set Aside"
        case .dropped: "Not for Me"
        case .planning: "Want to Read"
        }
    }

    var tint: Color {
        switch self {
        case .reading: .brandText
        case .completed: .successText
        case .paused: .warningText
        case .dropped: .dangerText
        case .planning: .textPrimary
        }
    }

    var tone: Palette.Tone {
        switch self {
        case .reading: .brand
        case .completed: .success
        case .paused: .warning
        case .dropped: .danger
        case .planning: .neutral
        }
    }

    var surface: Color? {
        switch self {
        case .reading: Palette.brand.opacity(Tint.opacity)
        case .completed: Palette.success.opacity(Tint.opacity)
        case .paused: Palette.warning.opacity(Tint.opacity)
        case .dropped: Palette.danger.opacity(Tint.opacity)
        case .planning: nil
        }
    }

    var onSurface: Color? {
        switch self {
        case .reading: Palette.brandText
        case .completed: Palette.successText
        case .paused: Palette.warningText
        case .dropped: Palette.dangerText
        case .planning: nil
        }
    }

    var icon: String {
        switch self {
        case .reading: "book"
        case .completed: "checkmark.circle"
        case .paused: "pause.circle"
        case .dropped: "xmark.circle"
        case .planning: "clock"
        }
    }
}
