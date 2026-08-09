//
//  AIConsentPromptView.swift
//  Arcanora
//
//  §17.1/file 18 step 1: two genuinely independent decisions, not one bundled toggle —
//  each layer defaults to declined unless the user explicitly turns it on. Non-blocking:
//  this sheet appears alongside an interpretation that's already streaming (or already
//  complete) using whatever consent already existed; the answer here only governs future
//  requests.
//

import SwiftUI

struct AIConsentPromptView: View {
    let request: AIConsentPromptRequest
    var onRespond: (_ historyGranted: Bool?, _ journalGranted: Bool?) -> Void
    var onDismiss: (() -> Void)?

    @State private var historyGranted = false
    @State private var journalGranted = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space24) {
            Text("Make future readings more personal?")
                .font(.title2)
                .foregroundStyle(Color.textPrimary)

            Text("With your permission, Arcanora can reference specific past readings or journal notes when interpreting a new one. Nothing leaves your device without your say-so, and you can change this any time in Settings \u{2192} Privacy.")
                .font(.bodyRead)
                .foregroundStyle(Color.textSecondary)

            VStack(spacing: Spacing.space12) {
                if request.needsHistoryDecision {
                    consentToggleRow(
                        title: "Reference past readings",
                        detail: "e.g. \u{201C}this echoes a card from three weeks ago.\u{201D}",
                        isOn: $historyGranted
                    )
                }
                if request.needsJournalDecision {
                    consentToggleRow(
                        title: "Reference journal notes",
                        detail: "Short, relevant excerpts only \u{2014} never your full journal.",
                        isOn: $journalGranted
                    )
                }
            }

            PrimaryButton(title: "Save preferences") {
                onRespond(
                    request.needsHistoryDecision ? historyGranted : nil,
                    request.needsJournalDecision ? journalGranted : nil
                )
            }
            TextButton(title: "Not now") {
                onDismiss?()
            }
        }
        .padding(Spacing.screenMargin)
        .background(Color.surfaceRaised)
        .presentationDetents([.medium])
    }

    private func consentToggleRow(title: String, detail: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            Toggle(title, isOn: isOn)
                .font(.bodyUI)
                .foregroundStyle(Color.textPrimary)
            Text(detail)
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(Spacing.space12)
        .background(Color.surfaceCard)
        .clipShape(RoundedRectangle(cornerRadius: Geometry.cardRadius, style: .continuous))
    }
}
