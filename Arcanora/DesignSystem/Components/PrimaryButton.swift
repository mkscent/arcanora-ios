//
//  PrimaryButton.swift
//  Arcanora
//
//  §6.5 Core components — Primary Button. Full-width, 52pt, terracotta fill, cream label
//  (ui.png reference) — a true capsule, bold display-serif type, optional trailing arrow
//  for "continue/advance" actions. One per screen.
//

import SwiftUI

private struct PrimaryButtonStyle: ButtonStyle {
    let showsArrow: Bool

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonLabel(configuration: configuration, showsArrow: showsArrow)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(configuration.isPressed ? Color.accentGoldDim : Color.accentGold)
            .clipShape(Capsule())
            .animation(Motion.instant, value: configuration.isPressed)
    }
}

private struct PrimaryButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let showsArrow: Bool

    var body: some View {
        HStack(spacing: Spacing.space8) {
            configuration.label
            if showsArrow {
                Image(systemName: "arrow.right")
            }
        }
        .font(.bodyRead)
        .fontWeight(.bold)
        .foregroundStyle(Color.inkOnGold)
    }
}

struct PrimaryButton: View {
    let title: String
    var showsArrow: Bool = false
    let action: () -> Void

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                // Real system Liquid Glass chrome (specular highlight + press morph) reads
                // noticeably better than approximating it by hand with `.glassEffect` on a
                // flat-tinted label — this is the one place a genuine `Button` lets us use
                // Apple's own prominent glass style instead of our custom `ButtonStyle`.
                Button(action: action) {
                    HStack(spacing: Spacing.space8) {
                        Text(title)
                        if showsArrow {
                            Image(systemName: "arrow.right")
                        }
                    }
                    .font(.bodyRead)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.inkOnGold)
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.accentGold)
                .buttonBorderShape(.capsule)
            } else {
                Button(title, action: action)
                    .buttonStyle(PrimaryButtonStyle(showsArrow: showsArrow))
            }
        }
        .frame(minHeight: Geometry.minTouchTarget)
    }
}

#Preview {
    VStack(spacing: Spacing.space16) {
        PrimaryButton(title: "Draw a card") {}
        PrimaryButton(title: "Continue", showsArrow: true) {}
    }
    .padding(Spacing.screenMargin)
    .background(Color.surfaceVoid)
}
