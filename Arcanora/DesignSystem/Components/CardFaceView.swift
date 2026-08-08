//
//  CardFaceView.swift
//  Arcanora
//
//  §6.5 Core components — Card Face.
//

import SwiftUI

struct CardFaceView: View {
    let artwork: Image
    var isReversed: Bool = false

    var body: some View {
        VStack(spacing: Spacing.space8) {
            artwork
                .resizable()
                .aspectRatio(CGSize(width: 1, height: Geometry.cardAspectRatio), contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous)
                        .strokeBorder(
                            isReversed ? Color.accentBurgundy : Color.textPrimary.opacity(0.12),
                            lineWidth: 0.5
                        )
                )
                .rotationEffect(.degrees(isReversed ? 180 : 0))
                .accessibilityHidden(true)

            // Reversal is never communicated by rotation alone — §6.11.
            if isReversed {
                Text("Reversed")
                    .overlineStyle()
                    .foregroundStyle(Color.accentBurgundy)
            }
        }
    }
}

#Preview {
    HStack(spacing: Spacing.space16) {
        CardFaceView(artwork: Image(systemName: "moon.stars.fill"))
        CardFaceView(artwork: Image(systemName: "sun.max.fill"), isReversed: true)
    }
    .padding(Spacing.ritualMargin)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.surfaceVoid)
}
