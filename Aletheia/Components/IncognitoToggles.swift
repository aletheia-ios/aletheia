//
//  IncognitoToggles.swift
//  Aletheia
//
//  Created by Angelo Carasig on 10/10/2026.
//

import SwiftUI

struct IncognitoToggles: View {
    @Binding var mode: IncognitoMode

    var body: some View {
        Toggle("Incognito", isOn: $mode.isOn)

        if mode.isOn {
            Toggle("Keep Progress and Trackers", isOn: $mode.keepsProgress)
        }
    }
}
