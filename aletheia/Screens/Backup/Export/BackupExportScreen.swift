//
//  BackupExportScreen.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct BackupExportScreen: View {
    @Environment(\.compositor) private var compositor
    @Environment(\.dimensions) private var dimensions

    @State private var phase: Phase = .idle
    @State private var showingExporter = false

    private enum Phase: Equatable {
        case idle
        case exporting
        case ready(LibraryBackupDocument, filename: String)
        case failed(String)
    }

    var body: some View {
        VStack(spacing: dimensions.spacing.space24) {
            Spacer()

            VStack(spacing: dimensions.spacing.space12) {
                Image(systemName: "shippingbox")
                    .font(.system(size: 48))
                    .foregroundStyle(Palette.brand)
                    .symbolEffect(.bounce, value: phase == .exporting)

                Text("Saves your series, progress and tracker links to a file.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, dimensions.screenMargin)
            }

            if case let .failed(reason) = phase {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.dangerText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, dimensions.screenMargin)
            }

            Spacer()

            Action
                .padding(.horizontal, dimensions.screenMargin)
                .padding(.bottom, dimensions.spacing.space24)
        }
        .navigationTitle("Backup Your Library")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.settle, value: phase)
        .fileExporter(
            isPresented: $showingExporter,
            document: exportedDocument,
            contentType: .aletheiaBackup,
            defaultFilename: exportedFilename
        ) { result in
            if case let .failure(error) = result {
                phase = .failed(Failure(error, fallback: "Couldn't save the backup").sentence)
            }
        }
    }

    private var exportedDocument: LibraryBackupDocument? {
        if case let .ready(document, _) = phase { document } else { nil }
    }

    private var exportedFilename: String? {
        if case let .ready(_, filename) = phase { filename } else { nil }
    }

    @ViewBuilder
    private var Action: some View {
        switch phase {
        case .idle, .failed:
            Button("Export Library") { Task { await export() } }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
                .frame(minHeight: dimensions.touchTarget)

        case .exporting:
            HStack(spacing: dimensions.spacing.space8) {
                ProgressView()
                Text("Exporting")
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: dimensions.touchTarget)

        case .ready:
            Button { showingExporter = true } label: {
                HStack(spacing: dimensions.spacing.space8) {
                    Image(systemName: "square.and.arrow.down")
                    Text("Save Backup")
                }
            }
            .buttonStyle(.glassProminent)
            .frame(maxWidth: .infinity)
            .frame(minHeight: dimensions.touchTarget)
        }
    }

    private func export() async {
        phase = .exporting

        do {
            let backup = try await LibraryBackupBuilder.build(database: compositor.database)
            let data = try LibraryBackupCodec.encode(backup)
            let stamp = Date.now.formatted(.iso8601.year().month().day())
            phase = .ready(LibraryBackupDocument(data: data), filename: "aletheia-backup-\(stamp)")
            showingExporter = true
        } catch {
            phase = .failed(Failure(error, fallback: "Something went wrong while building the backup.").sentence)
        }
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        BackupExportScreen()
    }
}
