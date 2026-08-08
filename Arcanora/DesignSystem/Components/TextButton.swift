//
//  TextButton.swift
//  Arcanora
//
//  §6.5 Core components — Text Button. Gold label, no container. Tertiary actions only.
//

import SwiftUI

struct TextButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.bodyUI)
                .foregroundStyle(Color.accentGold)
                .frame(minHeight: Geometry.minTouchTarget)
        }
    }
}

#Preview {
    TextButton(title: "See all") {}
        .padding(Spacing.screenMargin)
        .background(Color.surfaceVoid)
}
