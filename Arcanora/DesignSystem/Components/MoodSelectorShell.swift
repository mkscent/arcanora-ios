//
//  MoodSelectorShell.swift
//  Arcanora
//
//  §6.5 Core components — Mood Selector. Eight labelled options, two-row grid. Labels
//  always visible — icon-only mood pickers are ambiguous and inaccessible.
//

import SwiftUI

struct MoodSelectorShell: View {
    let options: [String]
    @Binding var selection: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.space8), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Spacing.space8) {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    Text(option)
                        .font(.caption)
                        .foregroundStyle(selection == option ? Color.surfaceVoid : Color.textPrimary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: Geometry.minTouchTarget)
                        .background(selection == option ? Color.accentGold : Color.surfaceCard)
                        .clipShape(RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous))
                }
                // §6.11: selection is conveyed by a gold fill for sighted users — this is
                // the non-visual equivalent, since VoiceOver never announces color changes.
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .animation(Motion.instant, value: selection)
    }
}

#Preview {
    MoodSelectorShell(
        options: ["Calm", "Anxious", "Hopeful", "Tired", "Grateful", "Uncertain", "Joyful", "Restless"],
        selection: .constant("Hopeful")
    )
    .padding(Spacing.screenMargin)
    .background(Color.surfaceVoid)
}
