//
//  VisibilityPicker.swift
//  Aletheia
//
//  Created by Angelo Carasig on 12/10/2026.
//

import SwiftUI

struct VisibilityPicker: View {
    let title: LocalizedStringKey
    @Binding var selection: Visibility
    let fallback: Visibility
    var options: [Visibility] = [.shown, .blurred, .hidden]
    var label: (Visibility) -> String = \.label

    var body: some View {
        Picker(title, selection: $selection) {
            Text("Default (\(label(fallback)))").tag(Visibility.unset)

            ForEach(options, id: \.self) { option in
                Text(label(option)).tag(option)
            }
        }
    }
}
