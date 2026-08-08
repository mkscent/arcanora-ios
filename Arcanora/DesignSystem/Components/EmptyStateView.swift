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
    EmptyStateView(message: "No readings yet.", actionTitle: "Draw your first card") {}
        .background(Color.surfaceVoid)
}
