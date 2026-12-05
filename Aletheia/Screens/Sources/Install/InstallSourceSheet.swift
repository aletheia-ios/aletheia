//
//  InstallSourceSheet.swift
//  Aletheia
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
    @State private var choice = TakeoverChoice()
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
                    UnavailableView(shownFailure.title, systemImage: "exclamationmark.triangle") {
                        Text(shownFailure.sentence)
                    } actions: {
                        if shownFailure.isRetryable {
                            Button("Try Again") { Task { await inspect() } }
                                .buttonStyle(.glassProminent)
                                .tint(.brand)
                        }
                    }
                } else {
                    Spinner()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(
                staged?.installedVersion == nil ? Text("Install Source") : Text("Update Source")
            )
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $picking) { picking in
                TakeoverCandidatesScreen(
                    candidates: shownStaged?.adopting[picking.slug] ?? [],
                    migrating: $choice.migrating)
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
                ? "Remove \(vacated.first.map(name) ?? "")?"
                : "Remove \(vacated.count) Replaced Sources?",
            isPresented: Binding(get: { !vacated.isEmpty }, set: { if !$0 { vacated = [] } })
        ) {
            Button("Remove", role: .destructive) { Task { await retire() } }
            Button("Keep", role: .cancel) { dismiss() }
        } message: {
            Text(
                vacated.count == 1
                    ? "Everything's moved over. It's empty now and does nothing."
                    : "Everything's moved over. They're empty now and do nothing."
            )
        }
        .task { await inspect() }
    }

    private func inspect() async {
        failure = nil
        defer { isWorking = false }
        do {
            #if DEBUG
                try await DemoMode.park("source-install")
                try DemoMode.fault("source-install-stage")
            #endif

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
            #if DEBUG
                try DemoMode.fault("source-install")
            #endif

            let emptied = try await compositor.installer.install(
                staged, from: listURL, builtWith: entry.builtWith, confirming: choice.confirmed,
                migrating: choice.migrating)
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
            do { try await compositor.installer.uninstall(slug: slug) } catch {
                failures.record(
                    "replaced source removal failed - \(slug), \(error)", category: .sources)
            }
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
                Text(shownName(staged.manifest))
                    .font(.title3)
                    .fontWeight(.semibold)

                if staged.manifest.contentRating == .adult {
                    AdultBadge()
                }
            }

            Text(shownDescription(staged.manifest))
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
        let listed = SourceCapability.listed.filter { staged.capabilities.contains($0) }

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
                            ?? AnyShapeStyle(.muted)
                    )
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
                    Spinner(tint: .onBrand).font(.footnote)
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
        if shownFailure != nil { return "Try Again" }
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
        let refused = TakeoverChoice.refused(in: staged).map(name)

        if !refused.isEmpty {
            Banner(
                title: Text(
                    refused.count == 1
                        ? "Claims a name it can't have" : "Claims names it can't have"),
                message: refused.count == 1
                    ? Text(
                        "It says it replaces \(refused.joined(separator: ", ")), which belongs to a different publisher. The claim was ignored."
                    )
                    : Text(
                        "It says it replaces \(refused.joined(separator: ", ")), which belong to other publishers. The claims were ignored."
                    ),
                systemImage: "hand.raised",
                tone: .danger
            )
        }
    }

    @ViewBuilder
    private func Takeovers(_ staged: SourceInstaller.Staged) -> some View {
        let takeovers = TakeoverChoice.offered(in: staged)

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
                                systemImage: choice.confirmed.contains(slug)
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

    private func name(_ slug: String) -> String {
        compositor.registry.source(slug: slug)?.descriptor.name ?? slug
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
        let candidates = choice.candidates(for: takeover, in: staged)

        if !candidates.isEmpty {
            let picked = choice.picked(for: takeover, in: staged)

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
            choice.toggle(confirming: slug, in: shownStaged)
        }
    }

    private func shownName(_ manifest: SourceManifest) -> String {
        #if DEBUG
            if let city = DemoSources.shared?.city(for: manifest.slug) { return city.name }
        #endif

        return manifest.name
    }

    private func shownDescription(_ manifest: SourceManifest) -> String {
        #if DEBUG
            if DemoSources.shared?.city(for: manifest.slug) != nil { return "" }
        #endif

        return manifest.description
    }

    private func shownHosts(_ manifest: SourceManifest) -> [String] {
        #if DEBUG
            if let host = DemoSources.shared?.city(for: manifest.slug)?.baseURL.host(),
                !manifest.hosts.isEmpty
            {
                return [host]
            }
        #endif

        return manifest.hosts
    }

    private func Hosts(_ staged: SourceInstaller.Staged) -> some View {
        VStack(alignment: .leading, spacing: dimensions.spacing.space8) {
            Text("REQUESTS IT CAN MAKE")
                .font(.caption2)
                .fontWeight(.semibold)
                .tracking(Layout.overlineTracking)
                .foregroundStyle(.secondary)

            ForEach(shownHosts(staged.manifest), id: \.self) { host in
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
