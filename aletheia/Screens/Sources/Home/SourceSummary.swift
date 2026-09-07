//
//  SourceSummary.swift
//  aletheia
//
//  Created by Angelo Carasig on 7/9/2026.
//

import SwiftUI

struct SourceSummary: View {
    let source: Source
    let record: SourceRecord?
    let vm: SourceHomeViewModel?

    @Environment(\.dimensions) private var dimensions
    @Environment(\.openURL) private var openURL

    private enum Layout {
        static let chipBorder: Double = 0.12
        static let chipFill: Double = 0.5
    }

    private struct Chip: Identifiable {
        let text: String
        let icon: String
        var tone: Palette.Tone = .neutral
        var action: (() -> Void)?

        var id: String { text + icon }
    }

    var body: some View {
        FlowLayout(spacing: dimensions.spacing.space8) {
            ForEach(chips) { Pill($0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func Pill(_ chip: Chip) -> some View {
        let content = HStack(spacing: dimensions.spacing.space4) {
            Image(systemName: chip.icon)
                .font(.caption2)

            Text(chip.text)
                .font(.caption)
                .fontWeight(.medium)

            if chip.action != nil {
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 8, weight: .bold))
                    .opacity(Layout.chipFill)
            }
        }
        .foregroundStyle(chip.tone.text)
        .padding(.horizontal, dimensions.spacing.space8)
        .padding(.vertical, dimensions.spacing.space4)
        .background(chip.tone.subtle, in: .capsule)
        .overlay {
            Capsule().strokeBorder(chip.tone.text.opacity(Layout.chipBorder), lineWidth: 1)
        }

        return Group {
            if let action = chip.action {
                content
                    .contentShape(.capsule)
                    .tappable(action: action)
            } else {
                content
            }
        }
    }

    private var chips: [Chip] {
        var chips: [Chip] = []

        if let successor = vm?.successor {
            chips.append(
                Chip(
                    text: "Replaced by \(Self.shortened(successor))",
                    icon: "arrow.left.arrow.right", tone: .warning))
        }

        let missing = source.missingSettings.count
        if missing > 0 {
            chips.append(
                Chip(
                    text: missing == 1 ? "1 setting left" : "\(missing) settings left",
                    icon: "slider.horizontal.3", tone: .brand))
        }

        if !SourceContract.speaks(source.descriptor.contractVersion) {
            chips.append(
                Chip(
                    text: "Needs a newer Aletheia", icon: "exclamationmark.triangle",
                    tone: .warning))
        }

        chips.append(Chip(text: version, icon: "tag"))
        chips.append(Chip(text: languages, icon: "globe"))

        if let installed = record?.installedDate {
            chips.append(Chip(text: relative(installed), icon: "clock"))
        }

        if let vm {
            chips.append(provenanceChip(vm))

            if vm.isAuthenticating {
                chips.append(
                    Chip(
                        text: credential(vm), icon: "key",
                        action: { Task { await vm.refreshCredential() } }))
            }
        }

        chips.append(
            Chip(
                text: sourceHost, icon: "safari",
                action: { openURL(source.descriptor.baseURL) }))
        chips.append(Chip(text: hash, icon: "number"))

        return chips
    }

    private func provenanceChip(_ vm: SourceHomeViewModel) -> Chip {
        switch vm.provenance {
        case .list(let host):
            Chip(text: Self.shortened(host), icon: "shippingbox")
        case .removedList(let host):
            Chip(text: "\(Self.shortened(host)) - removed", icon: "shippingbox", tone: .warning)
        case .file:
            Chip(text: "A file", icon: "doc")
        }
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

    private var sourceHost: String {
        Self.shortened(source.descriptor.baseURL.host() ?? source.descriptor.baseURL.absoluteString)
    }

    private var version: String {
        let installed = record?.version ?? ""
        return installed.isEmpty ? source.descriptor.version : installed
    }

    private var languages: String {
        let codes = source.descriptor.languages
        guard let first = codes.first else { return "All languages" }
        let remaining = codes.count - 1
        return remaining == 0
            ? first.rawValue.uppercased() : "\(first.rawValue.uppercased()) +\(remaining)"
    }

    private var hash: String {
        String((record?.hash ?? source.descriptor.fingerprint).prefix(7))
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: .now)
    }
}
