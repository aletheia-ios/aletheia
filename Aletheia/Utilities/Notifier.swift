//
//  Notifier.swift
//  Aletheia
//
//  Created by Angelo Carasig on 9/8/2026.
//

import Foundation
import UserNotifications

enum Notifier {
    static func prepare() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge, .provisional])
    }

    static func promote() async {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus

        guard status == .provisional || status == .notDetermined else { return }

        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func refreshed(
        added: Int, series: Int, checked: Int, failures: Int, skipped: Int
    ) async {
        let content = UNMutableNotificationContent()

        if added > 0 {
            content.title = "New Chapters"
            content.body =
                series == 1
                ? "\(added) new \(added == 1 ? "chapter" : "chapters") in one series."
                : "\(added) new \(added == 1 ? "chapter" : "chapters") across \(series) series."
            content.sound = .default
        } else {
            content.title = "Library Checked"
            content.body =
                checked == 1
                ? "No new chapters in one series."
                : "No new chapters in \(checked) series."
        }

        if skipped > 0 {
            content.body +=
                skipped == 1
                ? " One series skipped."
                : " \(skipped) series skipped."
        }

        if failures > 0 {
            content.body +=
                failures == 1
                ? " One source couldn't be reached."
                : " \(failures) sources couldn't be reached."
        }

        let request = UNNotificationRequest(
            identifier: "refresh.result",
            content: content,
            trigger: nil
        )

        try? await UNUserNotificationCenter.current().add(request)
    }

    static func metadataRefreshed(updated: Int, series: Int, failures: Int) async {
        let content = UNMutableNotificationContent()

        if updated > 0 {
            content.title = "Details Updated"
            content.body =
                series == 1
                ? "One series' details were refreshed."
                : "\(updated) of \(series) series had updated details."
        } else {
            content.title = "Details Checked"
            content.body =
                series == 1
                ? "One series' details are up to date."
                : "\(series) series' details are up to date."
        }

        if failures > 0 {
            content.body +=
                failures == 1
                ? " One source couldn't be reached."
                : " \(failures) sources couldn't be reached."
        }

        let request = UNNotificationRequest(
            identifier: "metadata.result",
            content: content,
            trigger: nil
        )

        try? await UNUserNotificationCenter.current().add(request)
    }
}
