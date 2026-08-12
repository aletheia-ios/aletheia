//
//  DatabaseRecord.swift
//  aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import GRDB
import Tagged

enum RecordError: Error {
    case missingIdentifier
}

protocol DatabaseRecord: FetchableRecord, MutablePersistableRecord, TableRecord {
    associatedtype ID = Tagged<Self, Int64>

    var id: ID? { get }

    static var databaseTableName: String { get }

    static func createTable(db: Database) throws

    static func createIndexes(db: Database) throws
}

// MARK: - Default Implementations

extension DatabaseRecord {
    static func createIndexes(db: Database) throws {
    }
}

// MARK: - Helper Extensions

extension DatabaseRecord {
    static func exists(in db: Database) throws -> Bool {
        try db.tableExists(databaseTableName)
    }

    static func drop(db: Database) throws {
        if try exists(in: db) {
            try db.drop(table: databaseTableName)
        }
    }
}
