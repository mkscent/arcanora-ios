//
//  InterpretationBlockShell.swift
//  Arcanora
//
//  §6.5 Core components — Interpretation Block. Serif body, 68-char measure, section
//  labels in overline. Streamed text rendering (§6.7) is wired at the call site.
//

import SwiftUI

struct InterpretationBlockShell<Content: View>: View {
    var label: String?
    @ViewBuilder var content: Content

    /// ≈68-character measure at Body Read's base size, scaled by Dynamic Type rather than
    /// pinned to a hard pixel width.
    @ScaledMetric(relativeTo: .body) private var measure: CGFloat = 440

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            if let label {
                Text(label)
                    .overlineStyle()
                    .foregroundStyle(Color.textTertiary)
            }
            content
                .font(.bodyRead)
                .lineSpacing(LineSpacing.bodyRead)
                .foregroundStyle(Color.textPrimary)
        }
        .frame(maxWidth: measure, alignment: .leading)
    }
}

#Preview {
    InterpretationBlockShell(label: "Upright") {
        Text("A moment of clarity arrives quietly, not as a thunderclap but as a settling — the sense of finally seeing a familiar room in daylight.")
    }
    .padding(Spacing.screenMargin)
    .background(Color.surfaceVoid)
}
