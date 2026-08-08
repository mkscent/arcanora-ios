//
//  PrimaryButton.swift
//  Arcanora
//
//  §6.5 Core components — Primary Button. Full-width, 52pt, gold fill, ink label.
//  One per screen.
//

import SwiftUI

private struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.bodyUI)
            .foregroundStyle(Color.surfaceVoid)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(configuration.isPressed ? Color.accentGoldDim : Color.accentGold)
            .clipShape(RoundedRectangle(cornerRadius: Geometry.buttonRadius, style: .continuous))
            .animation(Motion.instant, value: configuration.isPressed)
    }
}

struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(PrimaryButtonStyle())
            .frame(minHeight: Geometry.minTouchTarget)
    }
}

#Preview {
    PrimaryButton(title: "Draw a card") {}
        .padding(Spacing.screenMargin)
        .background(Color.surfaceVoid)
}
