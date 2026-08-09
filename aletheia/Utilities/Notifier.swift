//
//  Notifier.swift
//  aletheia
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

    static func newChapters(_ count: Int, series: Int) async {
        guard count > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = "New Chapters"
        content.body = series == 1
            ? "\(count) new \(count == 1 ? "chapter" : "chapters") in one series."
            : "\(count) new \(count == 1 ? "chapter" : "chapters") across \(series) series."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "refresh.newChapters",
            content: content,
            trigger: nil
        )

        try? await UNUserNotificationCenter.current().add(request)
    }
}
