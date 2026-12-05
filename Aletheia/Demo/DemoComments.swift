//
//  DemoComments.swift
//  Aletheia
//
//  Created by Angelo Carasig on 8/11/2026.
//

#if DEBUG
import Foundation

enum DemoComments {
    static var isOn: Bool { DemoMode.holds("comments-demo") || DemoMode.holds("comments-demo-empty") }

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

    static func replies(for commentId: String) -> [Comment] {
        guard commentId == "c2" else { return [] }

        let now = Date.now

        return [
            Comment(
                id: "c2a", author: .init(name: "aster"),
                body: [.text("Called it! The hints in the last chapter pointed straight at this turn, and I still didn't see it coming until the page actually turned. Lune's pacing here is really tight, so I'm rereading the scene now to catch what I missed.")],
                postedDate: now.addingTimeInterval(-82_800), likes: 4),
            Comment(
                id: "c2b", author: .init(name: "rin"),
                body: [.text("Same here, though I was less sure until the very last panel. The art does a lot of quiet work in this chapter, and the close-up on the window tells you more than the dialogue does if you look for it.")],
                postedDate: now.addingTimeInterval(-79_200), likes: 1),
            Comment(
                id: "c2c", author: .init(name: "hana"),
                body: [.text("The pacing in this chapter is so much better than the last one. Nothing drags, and every page ends on a small question that makes the next one hard to skip, which is exactly what a weekly chapter needs.")],
                postedDate: now.addingTimeInterval(-75_600), likes: 2),
            Comment(
                id: "c2d", author: .init(name: "noor"),
                body: [.text("I keep going back to the scene near the middle, where nobody speaks for three pages. It says more about the characters than any of the earlier arguments did, and I think it will matter later in the arc.")],
                postedDate: now.addingTimeInterval(-72_000), likes: 6),
            Comment(
                id: "c2e", author: .init(name: "teo"),
                body: [.text("Honestly the art carried this one. The shading on the rain-soaked street is gorgeous, and the small detail of the umbrella left behind on the bench made me stop and stare for a good minute before turning the page.")],
                postedDate: now.addingTimeInterval(-68_400), likes: 3),
            Comment(
                id: "c2f", author: .init(name: "iris"),
                body: [.text("I wasn't expecting the callback to the first chapter, but it landed perfectly. Now I want to reread the early volumes with this in mind, because a few lines I skimmed past suddenly read very differently.")],
                postedDate: now.addingTimeInterval(-64_800), likes: 5),
            Comment(
                id: "c2g", author: .init(name: "kai"),
                body: [.text("Not sure how I feel about the time skip. It made the emotional beat hit harder, but I missed the day to day moments we usually get between these two, so the reunion felt a little rushed to me overall.")],
                postedDate: now.addingTimeInterval(-61_200), likes: 2),
            Comment(
                id: "c2h", author: .init(name: "mei"),
                body: [.text("Still thinking about the last line of this chapter. It is short, almost casual, and yet it reframes everything that came before it. Looking forward to the next release more than I have in a long while.")],
                postedDate: now.addingTimeInterval(-57_600), likes: 8),
        ]
    }
}
#endif
