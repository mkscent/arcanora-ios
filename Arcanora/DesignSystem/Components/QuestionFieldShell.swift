//
//  QuestionFieldShell.swift
//  Arcanora
//
//  §6.5 Core components — Question Field. Multiline, auto-growing 1→4 lines, serif input
//  text, no visible box until focus. Placeholder rotation (§6.9) is wired in file 07.
//

import SwiftUI

struct QuestionFieldShell: View {
    @Binding var text: String
    var placeholder: String = ""

    @FocusState private var isFocused: Bool
    // §6.11/file 19: a 1–4 line cap reads as auto-grow at standard sizes, but at
    // accessibility Dynamic Type sizes a long question can genuinely need more lines —
    // capping it there would silently clip rather than reflow.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .font(.bodyRead)
            .lineSpacing(LineSpacing.bodyRead)
            .foregroundStyle(Color.textPrimary)
            .tint(Color.accentGold)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 1...12 : 1...4)
            .focused($isFocused)
            .padding(Spacing.space12)
            .background {
                if isFocused {
                    Color.clear.glassSurface(fallback: .clear, in: RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous)
                    .strokeBorder(isFocused ? Color.surfaceHairline : Color.clear, lineWidth: 0.5)
            )
            .animation(Motion.quick, value: isFocused)
    }
}

#Preview {
    QuestionFieldShell(text: .constant(""), placeholder: "What do you need clarity on?")
        .padding(Spacing.screenMargin)
        .background(Color.surfaceVoid)
}
