//
//  EmptyStateView.swift
//  Arcanora
//
//  §6.5 Core components — Empty State. Centred, single line of serif copy, one action.
//  No illustrations of empty boxes.
//

import SwiftUI

struct EmptyStateView: View {
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: Spacing.space16) {
            Text(message)
                .font(.bodyRead)
                .lineSpacing(LineSpacing.bodyRead)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                TextButton(title: actionTitle, action: action)
            }
        }
        .padding(Spacing.space24)
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    // §6.10: the reference example is deliberately an invitation, not an absence — this
    // component exists specifically to prevent "No readings yet." phrasing from spreading.
    EmptyStateView(message: "Your readings will gather here.", actionTitle: "Draw your first card") {}
        .background(Color.surfaceVoid)
}
