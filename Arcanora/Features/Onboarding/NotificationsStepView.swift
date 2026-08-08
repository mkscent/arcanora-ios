//
//  NotificationsStepView.swift
//  Arcanora
//
//  §7.2 step 6: requested only after step 5's reading completes, framed by what it
//  delivers rather than a generic system prompt. Skippable — declining is frictionless
//  and this step (and onboarding as a whole) never asks again in this session. This view
//  owns only the framing UI and the default time; file 17 owns actual scheduling.
//

import SwiftUI

struct NotificationsStepView: View {
    @Binding var dailyCardTime: Date
    let isRequesting: Bool
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(spacing: Spacing.space32) {
            Spacer()

            VStack(spacing: Spacing.space12) {
                Text("A card each morning?")
                    .font(.title1)
                    .foregroundStyle(Color.textPrimary)
                    .multilineTextAlignment(.center)
                Text("A quiet nudge to draw, at a time that suits you.")
                    .font(.bodyRead)
                    .foregroundStyle(Color.textSecondary)
                    .multilineTextAlignment(.center)
            }

            DatePicker("Daily card time", selection: $dailyCardTime, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .colorScheme(.dark)

            Spacer()

            VStack(spacing: Spacing.space12) {
                PrimaryButton(title: "Notify me", action: onAccept)
                    .disabled(isRequesting)
                TextButton(title: "Not now", action: onDecline)
                    .disabled(isRequesting)
            }
        }
        .padding(Spacing.ritualMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
