//
//  DemoComments.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/11/2026.
//

#if DEBUG
    import Foundation

    enum DemoComments {
        static var isOn: Bool {
            DemoMode.holds("comments-demo") || DemoMode.holds("comments-demo-empty")
        }

        static func page() -> CommentPage {
            guard !DemoMode.holds("comments-demo-empty") else { return CommentPage(items: []) }

            let now = Date.now

            return CommentPage(
                items: [
                    Comment(
                        id: "c1", author: .init(name: "mirae"),
                        body: [.text("good chapter")],
                        postedDate: now.addingTimeInterval(-3_600), likes: 42, replyCount: 2,
                        replies: [
                            Comment(
                                id: "c1a", author: .init(name: "kaito"),
                                body: [.text("yeah")],
                                postedDate: now.addingTimeInterval(-3_000), likes: 7)
                        ],
                        isPinned: true),
                    Comment(
                        id: "c2", author: .init(name: "lune"),
                        body: [.spoiler([.text("spoiler test")])],
                        postedDate: now.addingTimeInterval(-86_400), likes: 11, replyCount: 9),
                    Comment(
                        id: "c3", author: .init(name: "sora"),
                        body: [.text("edited comment")],
                        postedDate: now.addingTimeInterval(-172_800), likes: 3, isEdited: true),
                ],
                threadURL: URL(string: "https://example.com/thread/demo"))
        }
    }
#endif
