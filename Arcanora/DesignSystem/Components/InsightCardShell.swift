//
//  InsightCardShell.swift
//  Arcanora
//
//  §6.5 Core components — Insight Card. Raised surface, one statistic, one sentence of
//  meaning, one optional CTA. Never more than one insight per card.
//

import SwiftUI

struct InsightCardShell: View {
    let statistic: String
    let meaning: String
    var ctaTitle: String?
    var ctaAction: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space12) {
            Text(statistic)
                .font(.title2)
                .foregroundStyle(Color.textPrimary)
            Text(meaning)
                .font(.bodyUI)
                .lineSpacing(LineSpacing.bodyUI)
                .foregroundStyle(Color.textSecondary)
            if let ctaTitle, let ctaAction {
                TextButton(title: ctaTitle, action: ctaAction)
            }
        }
        .padding(Spacing.space16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
    }
}

#Preview {
    InsightCardShell(
        statistic: "3 of your last 5 readings",
        meaning: "drew a Cups card — a season leaning toward feeling over doing.",
        ctaTitle: "View pattern",
        ctaAction: {}
    )
    .padding(Spacing.screenMargin)
    .background(Color.surfaceVoid)
}
