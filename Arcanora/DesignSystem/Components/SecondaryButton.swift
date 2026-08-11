//
//  SecondaryButton.swift
//  Arcanora
//
//  §6.5 Core components — Secondary Button. Ghost: hairline border, cream label,
//  transparent fill.
//

import SwiftUI

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.bodyRead)
            .fontWeight(.bold)
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .overlay(
                Capsule().strokeBorder(Color.surfaceHairline, lineWidth: 0.5)
            )
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(Motion.instant, value: configuration.isPressed)
    }
}

struct SecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                // Real system glass (untinted) for the same reason as `PrimaryButton` —
                // Apple's own chrome sells "ghost glass" better than a hand-rolled one.
                Button(action: action) {
                    Text(title)
                        .font(.bodyRead)
                        .fontWeight(.bold)
                        .foregroundStyle(Color.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
            } else {
                Button(title, action: action)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .frame(minHeight: Geometry.minTouchTarget)
    }
}

#Preview {
    SecondaryButton(title: "Not now") {}
        .padding(Spacing.screenMargin)
        .background(Color.surfaceVoid)
}
