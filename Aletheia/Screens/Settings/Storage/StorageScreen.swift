//
//  StorageScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 17/9/2026.
//

import SwiftUI

struct StorageScreen: View {
    var atDownloads = false

    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var vm: StorageViewModel?
    @State private var confirmingPurge = false
    @State private var showingDownloads = false
    @State private var pushes = 0
    @State private var position = ScrollPosition(edge: .top)

    @AppStorage(Preferences.Key.downloadsMobileData)
    private var mobileData = Preferences.Default.downloadsMobileData

    @AppStorage(Preferences.Key.downloadsDeleteAfterReading)
    private var deleteAfterReading = Preferences.Default.downloadsDeleteAfterReading

    private enum Layout {
        static let sizeWidth: CGFloat = 64
        static let skeletonBar: CGFloat = 14
        static let skeletonOpacity = 0.1
    }

    private var phase: LoadPhase {
        vm?.sizes == nil ? .pending : .content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: dimensions.spacing.space24) {
                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("On This Device")

                    switch phase {
                    case .content:
                        VStack(spacing: dimensions.spacing.space12) {
                            ForEach(vm?.ranked ?? []) { folder in
                                Row(folder, bytes: vm?.sizes?[folder] ?? 0)
                            }
                        }
                        .transition(.opacity)
                    default:
                        Skeleton
                            .transition(.opacity)
                    }
                }
                .animation(.settle, value: phase)

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Manage")

                    SettingsCard(
                        title: "Clear Browsed Series",
                        systemImage: "trash",
                        detail: browsed == 0
                            ? "Nothing to clear right now"
                            : "\(browsed) series you looked at but never added",
                        enabled: browsed > 0
                    ) { confirmingPurge = true }

                    SettingsCard(
                        title: "Downloads",
                        systemImage: "arrow.down.circle",
                        detail: "See what each series takes up, and delete chapters"
                    ) {
                        pushes += 1
                        showingDownloads = true
                    }
                }

                VStack(alignment: .leading, spacing: dimensions.spacing.space12) {
                    SectionHeader("Downloads")

                    Choice("Mobile Data", detail: mobileData.detail) {
                        Picker("Mobile Data", selection: $mobileData) {
                            ForEach(MobileDataDownloads.allCases) { Text($0.label).tag($0) }
                        }
                    }

                    Choice("Delete After Reading", detail: deleteAfterReading.detail) {
                        Picker("Delete After Reading", selection: $deleteAfterReading) {
                            ForEach(DeleteAfterReading.allCases) { Text($0.label).tag($0) }
                        }
                    }
                }
                .animation(.settle, value: mobileData)
                .animation(.settle, value: deleteAfterReading)
            }
            .padding(.horizontal, dimensions.screenMargin)
            .padding(.vertical, dimensions.spacing.space16)
        }
        .scrollPosition($position)
        .onChange(of: phase) { _, phase in
            if atDownloads, phase == .content {
                withAnimation(.settle) { position.scrollTo(edge: .bottom) }
            }
        }
        .navigationTitle("Storage")
        .navigationSubtitle(subtitle)
        .sensoryFeedback(.impact(weight: .light), trigger: pushes)
        .navigationDestination(isPresented: $showingDownloads) {
            DownloadQueueScreen(downloads: compositor.downloads)
        }
        .task {
            let vm = vm ?? StorageViewModel(compositor: compositor)
            self.vm = vm
            await vm.load()
        }
        .alert("Clear Browsed Series?", isPresented: $confirmingPurge) {
            Button("Clear", role: .destructive) { Task { await vm?.purge() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This deletes \(browsed) series you looked at but never added to your library, along with any chapters downloaded for them.\n\nThey'll still be in your reading history, but you can't open them from there."
            )
        }
        .alert(vm?.failure?.title ?? "", isPresented: failing, presenting: vm?.failure) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.sentence)
        }
        .sensoryFeedback(.success, trigger: vm?.purged) { _, new in new != nil }
        .onChange(of: mobileData) { compositor.downloads.reconsider() }
    }

    private var browsed: Int { vm?.browsed ?? 0 }

    private var subtitle: Text {
        if let vm, vm.sizes != nil {
            Text(ByteCountFormatter.string(fromByteCount: vm.total, countStyle: .file) + " in use")
        } else {
            Text("What this app keeps on your device")
        }
    }

    private var failing: Binding<Bool> {
        Binding(get: { vm?.failure != nil }, set: { if !$0 { vm?.failure = nil } })
    }
}

extension StorageScreen {
    fileprivate func Row(_ folder: StorageViewModel.Folder, bytes: Int64?) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(folder.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(folder.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if let bytes {
                Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
            } else {
                RoundedRectangle(cornerRadius: dimensions.radius.radius4)
                    .fill(.primary.opacity(Layout.skeletonOpacity))
                    .frame(width: Layout.sizeWidth, height: Layout.skeletonBar)
            }
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    fileprivate func Choice(
        _ title: String, detail: String, @ViewBuilder picker: () -> some View
    ) -> some View {
        HStack(spacing: dimensions.spacing.space12) {
            VStack(alignment: .leading, spacing: dimensions.spacing.space4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }

            Spacer(minLength: 0)

            picker()
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
        }
        .padding(dimensions.spacing.space12)
        .frame(minHeight: dimensions.touchTarget)
        .background(
            Palette.surface,
            in: .rect(cornerRadius: dimensions.radius.radius12, style: .continuous)
        )
    }

    fileprivate var Skeleton: some View {
        VStack(spacing: dimensions.spacing.space12) {
            ForEach(StorageViewModel.Folder.allCases) { folder in
                Row(folder, bytes: nil)
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
