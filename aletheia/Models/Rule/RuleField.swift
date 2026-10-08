//
//  RuleField.swift
//  aletheia
//
//  Created by Angelo Carasig on 2/9/2026.
//

import Foundation

enum RuleField: String, Codable, CaseIterable, Identifiable, Hashable {
    case title
    case synopsis

    case status
    case publication
    case rating

    case tag
    case author
    case scanlator
    case source
    case tracker
    case collection

    case language
    case tracked
    case downloaded

    case unread
    case totalChapters
    case readChapters
    case furthestChapter

    case timeRead
    case sessions

    case addedDate
    case updatedDate
    case lastReadDate
    case lastCheckedDate
    case chapterPublishedDate

    case unknown

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = RuleField(rawValue: raw) ?? .unknown
    }

    static var selectable: [RuleField] {
        allCases.filter { $0 != .unknown }
    }

    enum Kind {
        case text
        case choice
        case reference
        case number
        case date
        case flag
        case unsupported
    }

    enum Reference: String {
        case tag
        case author
        case scanlator
        case source
        case collection
    }

    var label: String {
        switch self {
        case .title: "Title"
        case .synopsis: "Synopsis"
        case .status: "Reading Status"
        case .publication: "Publication Status"
        case .rating: "Content Rating"
        case .tag: "Tag"
        case .author: "Author"
        case .scanlator: "Scanlator"
        case .source: "Source"
        case .tracker: "Tracker"
        case .collection: "Collection"
        case .language: "Language"
        case .tracked: "Tracked"
        case .downloaded: "Downloaded"
        case .unread: "Unread Count"
        case .totalChapters: "Chapters"
        case .readChapters: "Chapters Read"
        case .furthestChapter: "Furthest Chapter Read"
        case .timeRead: "Time Read"
        case .sessions: "Reading Sessions"
        case .addedDate: "Date Added"
        case .updatedDate: "Last Updated"
        case .lastReadDate: "Last Read"
        case .lastCheckedDate: "Last Checked"
        case .chapterPublishedDate: "New Chapter"
        case .unknown: "Unsupported"
        }
    }

    var kind: Kind {
        switch self {
        case .title, .synopsis: .text
        case .status, .publication, .rating, .language: .choice
        case .tag, .author, .scanlator, .source, .collection, .tracker: .reference
        case .unread, .totalChapters, .readChapters, .furthestChapter, .timeRead, .sessions:
            .number
        case .addedDate, .updatedDate, .lastReadDate, .lastCheckedDate, .chapterPublishedDate: .date
        case .tracked, .downloaded: .flag
        case .unknown: .unsupported
        }
    }

    var reference: Reference? {
        switch self {
        case .tag: .tag
        case .author: .author
        case .scanlator: .scanlator
        case .source: .source
        case .collection: .collection
        case .tracker: nil
        default: nil
        }
    }

    var comparators: [RuleComparator] {
        switch self {
        case .title, .synopsis:
            [.contains, .notContains, .startsWith, .notStartsWith, .endsWith, .notEndsWith]

        case .tag, .author, .scanlator, .source, .collection:
            [.is, .isNot, .contains, .notContains, .startsWith, .notStartsWith]

        case .status, .publication, .rating, .language, .tracker, .tracked, .downloaded:
            [.is, .isNot]

        case .unread, .totalChapters, .readChapters, .furthestChapter, .timeRead, .sessions:
            [.is, .atLeast, .atMost]

        case .lastReadDate:
            [.within, .before, .after, .never]

        case .addedDate, .updatedDate, .lastCheckedDate, .chapterPublishedDate:
            [.within, .before, .after]

        case .unknown:
            []
        }
    }

    var choices: [String] {
        switch self {
        case .status: Status.ordered.map(\.rawValue)
        case .publication: Publication.ordered.map(\.rawValue)
        case .rating: Classification.ordered.map(\.rawValue)
        case .tracker: Tracker.allCases.map(\.rawValue)
        case .language: LanguageCode.allCases.map(\.rawValue)
        default: []
        }
    }

    func label(for choice: String) -> String {
        switch self {
        case .status: Status(rawValue: choice)?.label ?? choice
        case .publication: Publication(rawValue: choice)?.label ?? choice
        case .rating: Classification(rawValue: choice)?.label ?? choice
        case .tracker: Tracker(rawValue: choice)?.name ?? choice
        case .language: LanguageCode(rawValue: choice)?.displayName ?? choice
        default: choice
        }
    }

    func label(for number: Int) -> String {
        switch self {
        case .timeRead: ReadingFormat.duration(number * 60)
        default: "\(number)"
        }
    }

    var numbers: [Int] {
        switch self {
        case .timeRead:
            [
                5, 10, 15, 30, 45, 60, 90, 120, 180, 240, 300, 360, 480, 600, 900, 1200, 1800, 2400,
                3000, 6000,
            ]
        default: Array(0...50)
        }
    }

    var isSingleValued: Bool {
        self != .language
    }

    var value: RuleValue {
        switch kind {
        case .text: .text("")
        case .choice: .choice(choices.first ?? "")
        case .reference: .reference("")
        case .number: .number(self == .timeRead ? 60 : 1)
        case .date: .days(30)
        case .flag: .flag(true)
        case .unsupported: .unknown
        }
    }
}
