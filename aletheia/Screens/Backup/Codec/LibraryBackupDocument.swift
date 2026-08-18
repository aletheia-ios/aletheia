//
//  LibraryBackupDocument.swift
//  aletheia
//
//  Created by Angelo Carasig on 18/8/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct LibraryBackupDocument: FileDocument, Equatable {
    static var readableContentTypes: [UTType] { [.aletheiaBackup] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

extension UTType {
    static let aletheiaBackup = UTType(exportedAs: "moe.aletheia.backup")
}
