//
//  ReaderPresentation.swift
//  Aletheia
//
//  Created by Angelo Carasig on 1/12/2026.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class ReaderPresentation {
    var showingChapters = false
    var showingSources = false
    var showingSettings = false
    var showingFilters = false
    var showingInfo = false
    var showingComments = false
    var showingTranslationTerms = false
    var showingTranslationOptions = false
    var showingTranslationEngines = false
    var wandUnavailable: WandUnavailableSheet.Reason?
    var showingTranslationMarkers = false
    var confirmingReload = false
    var translationEngine = TranslationConfiguration.engine
    private(set) var incognitoNotice: IncognitoMode?
    var notingBookmark: PanelBookmarkRecord.ID?
    var panelNote = ""

    @ObservationIgnored private var incognitoNoticeTask: Task<Void, Never>?

    enum Notice {
        static let settle: Animation = .snappy(duration: 0.25)
        static let incognito: Duration = .seconds(4)
        static let bookmark: Duration = .seconds(4)
    }

    func translate(_ translation: TranslationStore) {
        guard !translation.mode.isActive else {
            translation.mode = .off
            return
        }

        if translation.termsSeen {
            translation.mode = .painting
        } else {
            showingTranslationTerms = true
        }
    }

    func startWand(
        pages: Set<ReaderPage>,
        translates: Bool = true,
        translation: TranslationStore,
        detector: Compositor.Detector
    ) {
        if let reason = WandUnavailableSheet.Reason(detector) {
            wandUnavailable = reason
            return
        }

        translation.wandFailed = false
        translation.wand = .init(id: UUID(), pages: pages, translates: translates)
    }

    func showIncognitoNotice(_ mode: IncognitoMode) {
        incognitoNoticeTask?.cancel()
        withAnimation(Notice.settle) { incognitoNotice = mode }
        AccessibilityNotification.Announcement(String(localized: "Incognito. \(mode.status)"))
            .post()

        incognitoNoticeTask = Task { @MainActor in
            try? await Task.sleep(for: Notice.incognito)
            guard !Task.isCancelled else { return }
            withAnimation(Notice.settle) { incognitoNotice = nil }
        }
    }

    func cancelNotice() {
        incognitoNoticeTask?.cancel()
    }

    func endNote() {
        notingBookmark = nil
        panelNote = ""
    }

    @discardableResult
    func saveNote(to model: ReaderViewModel?) -> Task<Void, Never>? {
        guard let id = notingBookmark else { return nil }
        let note = panelNote
        endNote()
        guard let model else { return nil }
        return Task { await model.setBookmarkNote(note, for: id) }
    }
}
