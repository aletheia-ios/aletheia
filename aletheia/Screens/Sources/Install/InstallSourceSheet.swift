//
//  InstallSourceSheet.swift
//  aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

struct InstallSourceSheet: View {
    let entry: SourceIndex.Entry
    let listURL: URL
    var elsewhere: String?
    var onInstalled: () -> Void = {}

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions
    @Environment(\.dismiss) private var dismiss

    @State private var staged: SourceInstaller.Staged?
    @State private var failure: Failure?
    @State private var isWorking = true
    @State private var confirmed: Set<String> = []
    @State private var migrating: Set<Int64> = []
    @State private var vacated: [String] = []
    @State private var picking: Picking?

    fileprivate struct Picking: Identifiable, Hashable {
        let slug: String
        var id: String { slug }
    }

    init(
        entry: SourceIndex.Entry, listURL: URL, elsewhere: String? = nil,
        onInstalled: @escaping () -> Void = {}
    ) {
        self.entry = entry
        self.listURL = listURL
        self.elsewhere = elsewhere
        self.onInstalled = onInstalled
    }

    private var shownStaged: SourceInstaller.Staged? { staged }

    private var shownFailure: Failure? { failure }

    private var isBusy: Bool { isWorking }

    var body: some View {
        NavigationStack {
            Group {
                if let shownStaged {
                    Summary(shownStaged)
                } else if let shownFailure {
                    ContentUnavailableView {
                        Label(shownFailure.title, systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(shownFailure.sentence)
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("Add Source")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $picking) { picking in
                TakeoverCandidatesScreen(
                    candidates: shownStaged?.adopting[picking.slug] ?? [],
                    migrating: $migrating)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        if let staged { compositor.installer.discard(staged) }
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
        .alert(
            vacated.count == 1
                ? "Remove \(vacated.first ?? "")?" : "Remove \(vacated.count) Old Sources?",
            isPresented: Binding(get: { !vacated.isEmpty }, set: { if !$0 { vacated = [] } })
        ) {
            Button("Remove", role: .destructive) { Task { await retire() } }
            Button("Keep", role: .cancel) { dismiss() }
        } message: {
            Text(
                "Everything it held moved across. Keeping it does no harm - it just has nothing left to answer for."
            )
        }
        .task { await inspect() }
    }

    private func inspect() async {
        defer { isWorking = false }
        do {
            staged = try await compositor.installer.stage(
                download: entry.downloadURL, expectedSHA: entry.sha256)
        } catch {
            AppLog.shared.log("source package read failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Load Source")
        }
    }

    private func install(_ staged: SourceInstaller.Staged) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let emptied = try await compositor.installer.install(
                staged, from: listURL, builtWith: entry.builtWith, confirming: confirmed,
                migrating: migrating)
            onInstalled()

            guard !emptied.isEmpty else { return dismiss() }
            vacated = emptied
        } catch {
            AppLog.shared.log("source installation failed - \(error)", category: .sources)
            failure = Failure(presenting: error, fallback: "Couldn't Install")
        }
    }

    private func retire() async {
        let failures = AppLog.Failures()
        defer { failures.finish(category: .sources) }
        for slug in vacated {
            do { try await compositor.installer.uninstall(slug: slug) }
            catch { failures.record("replaced source removal failed - \(slug), \(error)", category: .sources) }
        }
        vacated = []
        dismiss()
    }
}

extension InstallSourceSheet {
    fileprivate enum Layout {
        static let crest: CGFloat = 64
        static let glyphColumn: CGFloat = 28
        static let fillOpacity: Double = 0.05
        static let detailOpacity: Double = 0.8
        static let overlineTracking: CGFloat = 1.2
    }

    @ViewBuilder
    fileprivate func Summary(_ staged: SourceInstaller.Staged) -> some View {
        ScrollView {
            VStack(spacing: dimensions.spacing.space24) {
                Crest(staged)
                Elsewhere
                Facts(staged)
                Capabilities(staged)
                Hosts(staged)
                Takeovers(staged)
                Refusals(staged)

                if let shownFailure {
                    Banner(
                        title: Text(shownFailure.title),
                        message: Text(shownFailure.sentence),
                        systemImage: "exclamationmark.triangle.fill",
                        tone: .danger
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                Action(staged)
            }
            .animation(.smooth(duration: 0.25), value: shownFailure)
            .padding(dimensions.screenMargin)
        }
    }

    private func Crest(_ staged: SourceInstaller.Staged) -> some View {
        VStack(spacing: dimensions.spacing.space12) {
            SourceIcon(
                staged.directory.appendingPathComponent(SourcePackage.File.icon),
                size: Layout.crest, cornerRadius: dimensions.radius.radius16)

            HStack(spacing: dimensions.spacing.space8) {
                Text(staged.manifest.name)
                    .font(.title3)
                    .fontWeight(.semibold)

                if staged.manifest.contentRating == .adult {
                    AdultBadge()
                }
            }

            Text(staged.manifest.description)
                .font(.footnote)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func Facts(_ staged: SourceInstaller.Staged) -> some View {
        HStack(spacing: dimensions.spacing.space8) {
            Fact(version(staged), label: staged.installedVersion == nil ? "Version" : "Update")
            Fact(
                staged.manifest.languages.map(\.flag).joined(),
                label: staged.manifest.languages.count == 1 ? "Language" : "Languages")
            Fact(staged.size.formatted(.byteCount(style: .file)), label: "Download")
        }
    }

    private func Fact(_ value: String, label: String) -> some View {
        VStack(spacing: dimensions.spacing.space4) {
            Text(value)
                .font(.callout)
                .fontWeight(.medium)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(label.uppercased())
                .font(.caption2)
                .fontWeight(.semibold)
                .tracking(Layout.overlineTracking)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, dimensions.spacing.space12)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius12))
    }

    private func version(_ staged: SourceInstaller.Staged) -> String {
        guard let installed = staged.installedVersion else { return staged.manifest.version }
        return "\(installed) → \(staged.manifest.version)"
    }

    @ViewBuilder
    private func Capabilities(_ staged: SourceInstaller.Staged) -> some View {
        let listed = SourceCapability.allCases.filter { staged.capabilities.contains($0) }

        if !listed.isEmpty {
            VStack(spacing: dimensions.spacing.space8) {
                ForEach(listed, id: \.self) { capability in
                    Row(capability.glyph, title: capability.title, detail: capability.detail)
                }
            }
        }
    }

    private func Row(_ glyph: String, title: String, detail: String, tone: Palette.Tone? = nil)
        -> some View
    {
        HStack(alignment: .top, spacing: dimensions.spacing.space12) {
            Image(systemName: glyph)
                .font(.footnote)
                .foregroundStyle(tone.map { AnyShapeStyle($0.text) } ?? AnyShapeStyle(.secondary))
                .frame(width: Layout.glyphColumn)

            VStack(alignment: .leading, spacing: dimensions.spacing.space2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(
                        tone.map { AnyShapeStyle($0.text) } ?? AnyShapeStyle(.primary))

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(
                        tone.map { AnyShapeStyle($0.text.opacity(Layout.detailOpacity)) }
                            ?? AnyShapeStyle(.muted))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(dimensions.spacing.space12)
        .background(
            tone.map { AnyShapeStyle($0.subtle) }
                ?? AnyShapeStyle(.primary.opacity(Layout.fillOpacity)),
            in: .rect(cornerRadius: dimensions.radius.radius12)
        )
    }

    private func Action(_ staged: SourceInstaller.Staged) -> some View {
        Button {
            Task { await install(staged) }
        } label: {
            Group {
                if isBusy {
                    ProgressView().controlSize(.small).tint(.onBrand)
                } else {
                    Text(actionLabel(staged))
                        .contentTransition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .tint(.brand)
        .disabled(isBusy)
    }

    private func actionLabel(_ staged: SourceInstaller.Staged) -> String {
        if shownFailure != nil { return "Retry" }
        return staged.installedVersion == nil ? "Install" : "Update"
    }

    @ViewBuilder
    private var Elsewhere: some View {
        if let elsewhere {
            Banner(
                title: Text("Already installed from \(elsewhere)"),
                message: Text(
                    "Installing this one replaces it. Updates will come from this source list. Your series stay put."
                ),
                systemImage: "questionmark.circle",
                tone: .warning
            )
        }
    }

    @ViewBuilder
    private func Refusals(_ staged: SourceInstaller.Staged) -> some View {
        let refused = staged.manifest.takeovers.compactMap { takeover -> String? in
            if case .refused(let slug) = takeover { return slug }
            return nil
        }

        if !refused.isEmpty {
            Banner(
                title: Text(
                    refused.count == 1
                        ? "Claims a name it can't have" : "Claims names it can't have"),
                message: Text(
                    "It says it replaces \(refused.joined(separator: ", ")), which belongs to a different publisher. The claim was ignored."
                ),
                systemImage: "hand.raised",
                tone: .danger
            )
        }
    }

    @ViewBuilder
    private func Takeovers(_ staged: SourceInstaller.Staged) -> some View {
        let takeovers = staged.manifest.takeovers.filter {
            if case .refused = $0 { return false }
            return staged.adopting[$0.slug] != nil
        }

        if !takeovers.isEmpty {
            VStack(spacing: dimensions.spacing.space12) {
                ForEach(takeovers, id: \.slug) { takeover in
                    VStack(spacing: dimensions.spacing.space8) {
                        switch takeover {
                        case .sameNamespace(let slug):
                            Row(
                                "arrow.left.arrow.right", title: "Takes over \(name(slug))",
                                detail: holding(staged, slug: slug), tone: .brand)

                        case .needsConfirmation(let slug):
                            Banner(
                                title: Text("Wants to take over \(name(slug))"),
                                message: Text(claiming(staged, slug: slug)),
                                systemImage: confirmed.contains(slug)
                                    ? "checkmark.circle.fill" : "questionmark.circle",
                                tone: .warning,
                                action: { toggle(confirming: slug) }
                            )

                        case .refused:
                            EmptyView()
                        }

                        Candidates(staged, takeover: takeover)
                    }
                }
            }
        }
    }

    private func holding(_ staged: SourceInstaller.Staged, slug: String) -> String {
        guard staged.adopting[slug]?.isEmpty == false else {
            return "It holds nothing. Installing marks it replaced and leaves it in place."
        }
        return "Installing marks it replaced. Only the series you pick come across."
    }

    private func claiming(_ staged: SourceInstaller.Staged, slug: String) -> String {
        let base = "That name doesn't say who published it, so Aletheia can't check the claim."

        guard staged.adopting[slug]?.isEmpty == false else {
            return "\(base) It holds nothing, so allowing it only marks that source replaced."
        }
        return "\(base) Check which series should come across."
    }

    @ViewBuilder
    private func Candidates(
        _ staged: SourceInstaller.Staged, takeover: SourceManifest.Takeover
    ) -> some View {
        let slug = takeover.slug
        let candidates = staged.adopting[slug] ?? []
        let allowed: Bool = {
            if case .needsConfirmation = takeover { return confirmed.contains(slug) }
            return true
        }()

        if !candidates.isEmpty, allowed {
            let picked = migrating.intersection(candidates.map(\.seriesId)).count

            Banner(
                "\(picked) of ^[\(candidates.count) series](inflect: true) to move",
                message: "Pick which ones come across",
                systemImage: "checklist",
                tone: picked == 0 ? .warning : .brand,
                action: { picking = Picking(slug: slug) }
            )
        }
    }

    private func toggle(confirming slug: String) {
        withAnimation(.smooth(duration: 0.2)) {
            if confirmed.contains(slug) {
                confirmed.remove(slug)
                for candidate in shownStaged?.adopting[slug] ?? [] {
                    migrating.remove(candidate.seriesId)
                }
            } else {
                confirmed.insert(slug)
            }
        }
    }

    private func Hosts(_ staged: SourceInstaller.Staged) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text("REQUESTS IT CAN MAKE")
                .font(.caption2)
                .fontWeight(.semibold)
                .tracking(Layout.overlineTracking)
                .foregroundStyle(.secondary)

            ForEach(staged.manifest.hosts, id: \.self) { host in
                Label {
                    Text(host.contains("${") ? "your own server" : "*.\(host)")
                        .font(.caption)
                        .monospaced()
                } icon: {
                    Image(systemName: "globe")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if staged.manifest.hosts.isEmpty {
                Text("None: this source works offline.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Covers and pages load from wherever this source points them.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, dimensions.spacing.space4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(dimensions.spacing.space16)
        .glassEffect(.regular, in: .rect(cornerRadius: dimensions.radius.radius16))
    }
}
