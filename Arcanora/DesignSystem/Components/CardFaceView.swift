//
//  CardFaceView.swift
//  Arcanora
//
//  §6.5 Core components — Card Face.
//
//  §6.11/file 19: this is the one place VoiceOver labeling for a drawn/browsed card is
//  assembled, so every call site routes through it rather than re-deriving the phrasing.
//  `name` is optional only so decorative/preview usages can opt out — every real call site
//  must pass it. When present, the whole card becomes a single accessibility element
//  reading "{name}, reversed" (or just "{name}" upright) followed by the artwork
//  description as its value, exactly the phrasing §6.11 and file 19's acceptance criteria
//  require. Callers that also render the card's name as a separate sibling `Text` (grid
//  captions, artwork-section titles) must mark that sibling `.accessibilityHidden(true)` —
//  otherwise VoiceOver announces the name twice.
//

import SwiftUI

struct CardFaceView: View {
    let artwork: Image
    var isReversed: Bool = false
    var name: String?
    var artworkDescription: String?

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

            // Reversal is never communicated by rotation alone — §6.11. Absorbed into the
            // combined accessibility label below rather than read a second time.
            if isReversed {
                Text("Reversed")
                    .overlineStyle()
                    .foregroundStyle(Color.accentBurgundy)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(name == nil)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(artworkDescription ?? "")
    }

    private var accessibilityLabelText: String {
        guard let name else { return "" }
        return isReversed ? "\(name), reversed" : name
    }
}

#Preview {
    HStack(spacing: Spacing.space16) {
        CardFaceView(artwork: Image(systemName: "moon.stars.fill"), name: "The Moon", artworkDescription: "A wolf and a dog howl beneath a moon with a face, a crayfish emerging from a pool between two towers.")
        CardFaceView(artwork: Image(systemName: "sun.max.fill"), isReversed: true, name: "The Sun", artworkDescription: "A radiant child rides a white horse beneath a smiling sun.")
    }
    .padding(Spacing.ritualMargin)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.surfaceVoid)
}
