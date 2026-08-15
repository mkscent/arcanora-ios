//
//  TagPill.swift
//  Arcanora
//
//  Small rounded metadata pill (mood word, card name) used on Journal rows and the reading
//  screen. Mirrors the badge pattern already used by `HomeView`'s polarity/arcana badges —
//  extracted here so it isn't reimplemented per screen.
//

import SwiftUI

struct TagPill: View {
    enum Style {
        /// Sage-tinted fill — mood words ("hopeful", "restless").
        case tinted
        /// Hairline outline, no fill — factual metadata ("The Star", "Two of Cups · +2").
        case plain
    }

    let text: String
    var style: Style = .plain

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(style == .tinted ? Color.accentSageText : Color.textSecondary)
            .padding(.horizontal, Spacing.space12)
            .padding(.vertical, Spacing.space4)
            .background(pillBackground)
    }

    @ViewBuilder
    private var pillBackground: some View {
        switch style {
        case .tinted:
            Capsule().fill(Color.accentSage)
        case .plain:
            Capsule().strokeBorder(Color.surfaceHairline, lineWidth: 0.5)
        }
    }
}

#Preview {
    HStack(spacing: Spacing.space8) {
        TagPill(text: "hopeful", style: .tinted)
        TagPill(text: "The Star", style: .plain)
    }
    .padding(Spacing.screenMargin)
    .background(Color.surfaceVoid)
}
