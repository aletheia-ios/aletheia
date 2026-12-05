//
//  DeveloperScreen.swift
//  Aletheia
//
//  Created by Angelo Carasig on 5/9/2026.
//

import SwiftUI

#if DEBUG
    struct DeveloperScreen: View {
        @Environment(\.compositor) private var compositor
        @Environment(\.dimensions) private var dimensions

        @AppStorage(Preferences.Key.developerListURL) private var listURL = Preferences.Default
            .developerListURL
        @State private var status: String?
        @State private var credentialStatus: String?
        @State private var isWorking = false

        var body: some View {
            Form {
                Section {
                    TextField("http://mac.local:8080/index.json", text: $listURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("Local Index")
                } footer: {
                    Text(
                        "Added without the trust sheet, and synced on a changed checksum rather than a changed version."
                    )
                }

                Section {
                    Button("Add as Source List") { Task { await add() } }
                        .disabled(isWorking || url == nil)

                    Button("Sync Now") { Task { await sync() } }
                        .disabled(isWorking || url == nil)
                } footer: {
                    if let status {
                        Text(status)
                    }
                }

                Section {
                    Button("Flush Source Credentials", role: .destructive) { flush() }
                } header: {
                    Text("Source Auth")
                } footer: {
                    Text(
                        credentialStatus
                            ?? "Forgets every captured cookie so the next request walks into the wall again. Sign-ins you typed and tracker accounts are left alone."
                    )
                }
            }
            .navigationTitle("Developer")
            .navigationBarTitleDisplayMode(.inline)
        }

        private var url: URL? {
            let trimmed = listURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed), url.scheme == "http" || url.scheme == "https"
            else { return nil }
            return SourceLists.normalised(url)
        }

        private func flush() {
            Task {
                let flushed = await compositor.requester.flush()
                credentialStatus =
                    flushed.isEmpty
                    ? "Nothing was stored"
                    : "Flushed \(flushed.count): \(flushed.map(short).joined(separator: ", "))"
            }
        }

        private func short(_ slug: String) -> String {
            slug.split(separator: ".").last.map(String.init) ?? slug
        }

        private func add() async {
            guard let url else { return }
            isWorking = true
            defer { isWorking = false }

            do {
                let list = try await compositor.lists.add(url: url)
                status =
                    "Added \(list.name) with \(list.count == 1 ? "1 source" : "\(list.count) sources")"
            } catch {
                status = String(describing: error)
            }
        }

        private func sync() async {
            guard let url else { return }
            isWorking = true
            defer { isWorking = false }

            do {
                guard let list = try await compositor.lists.all().first(where: { $0.id == url })
                else {
                    status = "That list isn't added yet"
                    return
                }
                let changed = try await compositor.lists.sync(list)
                status =
                    switch changed {
                    case 0: "Nothing changed"
                    case 1: "Reinstalled 1 source"
                    default: "Reinstalled \(changed) sources"
                    }
            } catch {
                status = String(describing: error)
            }
        }
    }
#endif
