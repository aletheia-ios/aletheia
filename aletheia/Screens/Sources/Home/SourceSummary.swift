//
//  SourceSummary.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import SwiftUI

struct SourceSummary: View {
    let source: Source
    let vm: SourceHomeViewModel?
    var onSettings: () -> Void

    @Environment(\.dimensions) private var dimensions

    private struct Notice: Identifiable {
        let id: String
        let text: Text
        let icon: String
        let tone: Palette.Tone
        var action: (label: String, run: () -> Void)?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
            ForEach(notices) { Banner($0) }

            if let vm, vm.isAuthenticating {
                Credential(vm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func Banner(_ notice: Notice) -> some View {
        let content = HStack(spacing: dimensions.spacing.space8) {
            Image(systemName: notice.icon)

            notice.text
                .fontWeight(.medium)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let action = notice.action {
                HStack(spacing: dimensions.spacing.space2) {
                    Text(action.label)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                }
                .fontWeight(.semibold)
            }
        }
        .font(.subheadline)
        .foregroundStyle(notice.tone.text)
        .padding(dimensions.spacing.space12)
        .background(notice.tone.subtle, in: .rect(cornerRadius: dimensions.radius.radius12))

        return Group {
            if let action = notice.action {
                content
                    .contentShape(.rect)
                    .tappable(action: action.run)
            } else {
                content
            }
        }
    }

    private func Credential(_ vm: SourceHomeViewModel) -> some View {
        HStack(spacing: dimensions.spacing.space4) {
            Image(systemName: "key")
                .font(.caption2)

            Text(credential(vm))
                .font(.caption)
                .fontWeight(.medium)

            Image(systemName: "arrow.clockwise")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(.brandText)
        .padding(.horizontal, dimensions.spacing.space8)
        .padding(.vertical, dimensions.spacing.space4)
        .background(.brandSubtle, in: .capsule)
        .contentShape(.capsule)
        .tappable { Task { await vm.refreshCredential() } }
        .accessibilityHint("Refreshes the sign-in")
    }

    private var notices: [Notice] {
        var notices: [Notice] = []

        let missing = source.missingSettings.count
        if missing > 0 {
            notices.append(
                Notice(
                    id: "settings",
                    text: Text("^[\(missing) setting](inflect: true) left to fill in"),
                    icon: "slider.horizontal.3", tone: .brand,
                    action: ("Set Up", onSettings)))
        }

        if let successor = vm?.successor {
            notices.append(
                Notice(
                    id: "successor",
                    text: Text("Replaced by \(Self.shortened(successor))"),
                    icon: "arrow.left.arrow.right", tone: .warning))
        }

        if !SourceContract.speaks(source.descriptor.contractVersion) {
            notices.append(
                Notice(
                    id: "contract",
                    text: Text("Needs a newer version of Aletheia"),
                    icon: "exclamationmark.triangle", tone: .warning))
        }

        if case .removedList(let host) = vm?.provenance {
            notices.append(
                Notice(
                    id: "list",
                    text: Text("From \(Self.shortened(host)), which you've removed"),
                    icon: "shippingbox", tone: .warning))
        }

        return notices
    }

    private func credential(_ vm: SourceHomeViewModel) -> String {
        if vm.isRefreshingCredential { return "Refreshing" }
        guard let captured = vm.credentialCaptured else { return "Signed in" }
        return "Signed in \(relative(captured))"
    }

    private static func shortened(_ host: String) -> String {
        let trimmed = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let parts = trimmed.split(separator: ".")
        guard parts.count > 2 else { return trimmed }
        return parts.suffix(2).joined(separator: ".")
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: .now)
    }
}
