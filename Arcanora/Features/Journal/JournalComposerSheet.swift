//
//  JournalComposerSheet.swift
//  Arcanora
//
//  §7.6 step 2/3. The reflection question is context (a label above the field), never
//  pre-filled text inside it. Save is optimistic: `viewModel.save()` is a synchronous local
//  Core Data write, so calling `dismiss()` immediately after it — with no `await`, no
//  network call in between — is what makes the <100ms perceived dismiss true.
//

import SwiftUI

struct JournalComposerSheet: View {
    @StateObject var viewModel: JournalComposerViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNoteFocused: Bool
    @State private var saveErrorMessage: String?
    var onSaved: ((JournalEntry?) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space24) {
                if let question = viewModel.reflectionQuestion, !question.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.space4) {
                        Text("Your question")
                            .overlineStyle()
                            .foregroundStyle(Color.textTertiary)
                        Text(question)
                            .font(.bodyRead)
                            .foregroundStyle(Color.textSecondary)
                    }
                }

                TextField("Write freely…", text: $viewModel.note, axis: .vertical)
                    .font(.bodyRead)
                    .foregroundStyle(Color.textPrimary)
                    .lineSpacing(LineSpacing.bodyRead)
                    .focused($isNoteFocused)
                    .lineLimit(4...20)

                VStack(alignment: .leading, spacing: Spacing.space8) {
                    Text("Mood")
                        .overlineStyle()
                        .foregroundStyle(Color.textTertiary)
                    MoodSelectorShell(options: viewModel.availableMoodLabels, selection: $viewModel.selectedMoodLabel)
                }

                tagsSection
            }
            .padding(Spacing.screenMargin)
            // Room for the pinned Save button.
            .padding(.bottom, Spacing.space96)
        }
        .background(Color.surfaceRaised)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.space8) {
                // §6.10 Error state: a failed save keeps the sheet open with the note
                // intact, rather than dismissing and silently discarding it.
                if let saveErrorMessage {
                    Text(saveErrorMessage)
                        .font(.caption)
                        .foregroundStyle(Color.accentBurgundy)
                        .multilineTextAlignment(.center)
                }
                PrimaryButton(title: "Save") {
                    guard let entry = viewModel.save() else {
                        saveErrorMessage = "That didn't save. Try again?"
                        return
                    }
                    dismiss()
                    onSaved?(entry)
                }
            }
            .padding(Spacing.screenMargin)
            .background(Color.surfaceRaised)
        }
        .onAppear { isNoteFocused = true }
        // §6.11/file 19: the sheet otherwise relies entirely on the system swipe-down
        // gesture to cancel — no on-screen affordance for a Voice Control user, or a
        // keyboard-only/switch-control user with no reliable swipe gesture.
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    // MARK: - Tags

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.space8) {
            Text("Tags")
                .overlineStyle()
                .foregroundStyle(Color.textTertiary)

            if !viewModel.suggestedTagLabels.isEmpty {
                chipGrid(viewModel.suggestedTagLabels)
            }

            HStack(spacing: Spacing.space8) {
                TextField("Add a tag", text: $viewModel.tagInput)
                    .font(.bodyUI)
                    .foregroundStyle(Color.textPrimary)
                    .padding(Spacing.space12)
                    .background(Color.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: Geometry.inputRadius, style: .continuous))
                    .onSubmit { viewModel.addTypedTag() }
                TextButton(title: "Add") { viewModel.addTypedTag() }
            }

            let customTags = viewModel.selectedTagLabels.subtracting(viewModel.suggestedTagLabels)
            if !customTags.isEmpty {
                chipGrid(customTags.sorted())
            }
        }
    }

    private func chipGrid(_ labels: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: Spacing.space8)], spacing: Spacing.space8) {
            ForEach(labels, id: \.self) { label in
                tagChip(label)
            }
        }
    }

    private func tagChip(_ label: String) -> some View {
        let isSelected = viewModel.selectedTagLabels.contains(label)
        return Button {
            viewModel.toggleTag(label)
        } label: {
            Text(label)
                .font(.bodyUI)
                .foregroundStyle(isSelected ? Color.surfaceVoid : Color.textPrimary)
                .padding(.horizontal, Spacing.space16)
                .frame(minHeight: Geometry.minTouchTarget)
                .frame(maxWidth: .infinity)
                .background(isSelected ? Color.accentGold : Color.surfaceCard)
                .clipShape(RoundedRectangle(cornerRadius: Geometry.chipRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        // §6.11: selection is conveyed by a gold fill for sighted users — VoiceOver never
        // announces color, so this is the non-visual equivalent.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
