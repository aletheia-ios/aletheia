//
//  ReadChapterButton.swift
//  Aletheia
//
//  Created by Angelo Carasig on 26/10/2026.
//

import SwiftUI

struct ReadChapterButton: View {
    let target: ContinueTarget
    let action: () -> Void

    var body: some View {
        let number = ReadingFormat.number(target.number)
        let resuming = if case .resume = target { true } else { false }

        Button(
            resuming ? "Continue Chapter \(number)" : "Read Chapter \(number)",
            systemImage: "book", action: action)
    }
}
