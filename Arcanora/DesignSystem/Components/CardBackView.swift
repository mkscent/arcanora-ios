//
//  CardBackView.swift
//  Arcanora
//
//  §6.5 Core components — Card Back. A single, non-animated back, used for all undrawn
//  cards and as the shuffle unit. Animation of this view happens at the call site (file 04).
//

import SwiftUI

struct CardBackView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous)
            .fill(Color.surfaceCard)
            .aspectRatio(CGSize(width: 1, height: Geometry.cardAspectRatio), contentMode: .fit)
            .overlay(
                RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous)
                    .strokeBorder(Color.textPrimary.opacity(0.12), lineWidth: 0.5)
            )
            .overlay(
                Image(systemName: "moon.stars")
                    .font(.title2)
                    .foregroundStyle(Color.accentGold)
            )
            .accessibilityLabel("Face-down card")
    }
}

#Preview {
    CardBackView()
        .padding(Spacing.ritualMargin)
        .frame(width: 200)
        .background(Color.surfaceVoid)
}
