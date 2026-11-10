//
//  Wallpaper.swift
//  Aletheia
//
//  Created by Angelo Carasig on 30/8/2026.
//

import SwiftUI

extension View {
    func wallpaper() -> some View {
        background {
            Palette.canvas
                .ignoresSafeArea()
        }
    }
}
